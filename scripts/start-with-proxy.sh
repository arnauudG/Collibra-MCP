#!/usr/bin/env bash
set -e

# Structured logging functions
log_info() {
    echo "{\"timestamp\":\"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",\"level\":\"INFO\",\"service\":\"mcp-server\",\"message\":\"$1\"}"
}

log_error() {
    echo "{\"timestamp\":\"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",\"level\":\"ERROR\",\"service\":\"mcp-server\",\"message\":\"$1\"}" >&2
}

log_debug() {
    if [ "${LOG_LEVEL:-INFO}" = "DEBUG" ]; then
        echo "{\"timestamp\":\"$(date -u +"%Y-%m-%dT%H:%M:%SZ")\",\"level\":\"DEBUG\",\"service\":\"mcp-server\",\"message\":\"$1\"}"
    fi
}

log_info "Starting Collibra MCP server"

# Determine which chip binary to use
if [ -f "mcp-binary/chip-0.0.19-linux-arm64" ]; then
  CHIP="mcp-binary/chip-0.0.19-linux-arm64"
  log_info "Using ARM64 chip binary"
elif [ -f "mcp-binary/chip-0.0.19-linux-amd64" ]; then
  CHIP="mcp-binary/chip-0.0.19-linux-amd64"
  log_info "Using AMD64 chip binary"
else
  log_error "No MCP binary found"
  exit 1
fi

# 🔴 REQUIRED env vars (owned by MCP server for Collibra authentication)
: "${COLLIBRA_URL:?Missing COLLIBRA_URL}"
: "${COLLIBRA_MCP_USERNAME:?Missing COLLIBRA_MCP_USERNAME}"
: "${COLLIBRA_MCP_PASSWORD:?Missing COLLIBRA_MCP_PASSWORD}"

MCP_PORT="${COLLIBRA_MCP_HTTP_PORT:-8081}"
log_info "Configuration: MCP_PORT=$MCP_PORT, COLLIBRA_URL=$COLLIBRA_URL"

# Trap signals to cleanup
cleanup() {
  log_info "Shutting down gracefully..."
  [ -n "$CHIP_PID" ] && kill $CHIP_PID 2>/dev/null || true
  if [ -f /var/run/haproxy/haproxy.pid ]; then
    haproxy -f haproxy.cfg -D -sf $(cat /var/run/haproxy/haproxy.pid) 2>/dev/null || true
    kill $(cat /var/run/haproxy/haproxy.pid) 2>/dev/null || true
  fi
  log_info "Shutdown complete"
  exit 0
}
trap cleanup SIGTERM SIGINT

# Start chip binary in background (binds to localhost:8081)
log_info "Starting chip binary on localhost:$MCP_PORT"
"$CHIP" \
  --mode "${COLLIBRA_MCP_MODE:-http-streamable}" \
  --port "$MCP_PORT" \
  --api-url "${COLLIBRA_URL}" \
  --api-username "${COLLIBRA_MCP_USERNAME}" \
  --api-password "${COLLIBRA_MCP_PASSWORD}" \
  ${COLLIBRA_MCP_API_SKIP_TLS_VERIFY:+--skip-tls-verify} &

CHIP_PID=$!
log_info "Chip binary started with PID: $CHIP_PID"

# Wait for chip to start and verify it's running and listening
log_info "Waiting for chip binary to be ready..."
for i in {1..30}; do
  if ! kill -0 $CHIP_PID 2>/dev/null; then
    log_error "Chip binary failed to start"
    exit 1
  fi
  # Test if chip is listening on localhost:8081 and responding to HTTP
  if timeout 1 bash -c "echo > /dev/tcp/localhost/$MCP_PORT" 2>/dev/null; then
    # Also test HTTP response to ensure it's fully ready
    if curl -s -f -X POST http://localhost:$MCP_PORT/mcp \
      -H "Content-Type: application/json" \
      -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' > /dev/null 2>&1; then
      log_info "Chip binary is ready and responding on localhost:$MCP_PORT"
      break
    fi
  fi
  if [ $i -eq 30 ]; then
    log_error "Chip binary did not start listening on localhost:$MCP_PORT after 30 seconds"
    exit 1
  fi
  log_debug "Waiting for chip to be ready (attempt $i/30)..."
  sleep 1
done

# Use haproxy as HTTP reverse proxy from 0.0.0.0:8080 to localhost:8081
PROXY_PORT=8080
log_info "Starting HAProxy reverse proxy: 0.0.0.0:$PROXY_PORT -> localhost:$MCP_PORT"

# Start haproxy with our config
# Create directory for PID file if it doesn't exist
mkdir -p /var/run/haproxy
haproxy -f haproxy.cfg -D -p /var/run/haproxy/haproxy.pid

# Verify haproxy is running and wait a moment for it to initialize
sleep 2
if [ ! -f /var/run/haproxy/haproxy.pid ]; then
  log_error "HAProxy failed to start"
  kill $CHIP_PID 2>/dev/null || true
  exit 1
fi

HAPROXY_PID=$(cat /var/run/haproxy/haproxy.pid)
log_info "HAProxy started with PID: $HAPROXY_PID"

# Test if haproxy is listening
if timeout 1 bash -c "echo > /dev/tcp/localhost/$PROXY_PORT" 2>/dev/null; then
  log_info "HAProxy is listening on 0.0.0.0:$PROXY_PORT"
else
  log_error "HAProxy may not be listening properly"
fi

log_info "MCP server fully initialized. Chip PID: $CHIP_PID, HAProxy PID: $HAPROXY_PID"

# Keep script alive and wait for processes
while true; do
  if ! kill -0 $CHIP_PID 2>/dev/null; then
    log_error "Chip binary exited unexpectedly, shutting down..."
    if [ -f /var/run/haproxy/haproxy.pid ]; then
      haproxy -f haproxy.cfg -D -sf $(cat /var/run/haproxy/haproxy.pid) 2>/dev/null || true
    fi
    exit 1
  fi
  if [ -f /var/run/haproxy/haproxy.pid ]; then
    if ! kill -0 $(cat /var/run/haproxy/haproxy.pid) 2>/dev/null; then
      log_error "HAProxy exited unexpectedly, shutting down..."
      kill $CHIP_PID 2>/dev/null || true
      exit 1
    fi
  else
    log_error "HAProxy PID file missing, shutting down..."
    kill $CHIP_PID 2>/dev/null || true
    exit 1
  fi
  log_debug "Health check: Chip PID $CHIP_PID and HAProxy PID $HAPROXY_PID are running"
  sleep 5
done