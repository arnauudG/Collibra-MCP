#!/usr/bin/env bash
# Health check script for Kubernetes probes
# Returns 0 (success) if MCP server is healthy, 1 otherwise

set -e

# Inside container: chip is on 8081, HAProxy proxies to 8080
# We test chip directly to ensure it's responsive
CHIP_PORT="${COLLIBRA_MCP_HTTP_PORT:-8081}"
HAPROXY_PORT=8080
TIMEOUT=5

# Try HAProxy first (external port)
response=$(curl -s -f -m $TIMEOUT -X POST "http://localhost:$HAPROXY_PORT/mcp" \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"healthcheck","version":"1.0"}}}' 2>&1)

exit_code=$?

if [ $exit_code -eq 0 ]; then
  # Check if response contains expected fields (simple validation)
  if echo "$response" | grep -q '"jsonrpc"'; then
    exit 0  # Healthy
  else
    echo "Health check failed: invalid response format"
    exit 1
  fi
else
  echo "Health check failed: curl exit code $exit_code"
  exit 1
fi
