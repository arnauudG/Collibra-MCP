# Collibra MCP Server

A **Dockerized Model Context Protocol (MCP) server** that exposes Collibra Data Governance metadata as part of an agent stack.

> **Purpose**: Provide access to governed metadata (assets, glossary, classifications, data contracts) for integration into agent workflows and UIs — **read‑only by default**.

**Used by:** The **Governance Agent** in the parent repo (`../`) connects to this server at `COLLIBRA_MCP_SERVER_URL` (default `http://localhost:8080/mcp`) to run planner loops and answer governance questions. The agent does not send Collibra credentials; this server owns them.

---

## Key Characteristics

* **Docker-first & portable**: Same image, same commands on Linux and macOS
* **Read-only by default**: Write operations disabled unless explicitly enabled
* **Environment-driven**: No hardcoded config or secrets
* **Stateless**: Safe to restart, easy to scale
* **HTTP mode**: Exposes MCP protocol over HTTP for agent integration

---

## Quick Start

### 1) Set required environment variables

These variables are used by the MCP server to authenticate with Collibra:

```bash
export COLLIBRA_URL="https://your-instance.collibra.com"
export COLLIBRA_MCP_USERNAME="service-account-username"
export COLLIBRA_MCP_PASSWORD="service-account-password"
```

### 2) Start the server

```bash
just start
```

> `just start` automatically runs setup, builds the image if needed, and starts the container with resource limits.

**Resource Limits Applied:**
- **CPU:** 0.1-0.5 cores (10-50% of 1 CPU)
- **Memory:** 256-512MB

**Alternative (direct docker-compose):**

```bash
docker-compose up -d
```

---

### 3) Verify

```bash
just status
just test
```

Server endpoint:

```
http://127.0.0.1:8080/mcp
```

### Testing with curl

The MCP protocol uses **`tools/list`** (with a slash), not `tools.list`. Example:

```bash
curl -s -X POST http://localhost:8080/mcp \
  -H "Content-Type: application/json" \
  -d '{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}'
```

If the server returns a session/initialization error, the client may need to send `initialize` and `initialized` first (MCP handshake). The Governance Agent uses the FastMCP client, which handles that automatically.

---

## Integration

This server is designed to be integrated into an agent stack or UI. The MCP endpoint is available at:

```
http://127.0.0.1:8080/mcp
```

Connect your agent or application to this endpoint to access Collibra metadata.

---

## Example Use Cases

* “What data assets do we have?”
* “Search for customer-related datasets”
* “What does ‘Customer’ mean in our business glossary?”
* “List available data contracts”
* “Which assets are classified as PII?”

---

## Deployment Model

### Local / POC

```bash
docker run -d \
  --name collibra-mcp-server \
  -p 8080:8080 \
  -e COLLIBRA_URL=$COLLIBRA_URL \
  -e COLLIBRA_MCP_USERNAME=$COLLIBRA_MCP_USERNAME \
  -e COLLIBRA_MCP_PASSWORD=$COLLIBRA_MCP_PASSWORD \
  --cpus="0.5" \
  --memory="512m" \
  collibra-mcp-server:latest
```

**Resource Limits:**
- CPU: 0.5 cores maximum
- Memory: 512MB maximum

### Production-ready

* Push image to enterprise registry (ACR / Artifactory)
* Deploy on:

  * Private VM + Docker (with resource limits)
  * Azure Container Apps (private ingress)
  * AKS (see `../k8s/mcp-deployment.yaml`)
* Inject secrets via Key Vault / secret manager

> Same image, no code changes. Resource limits enforced at orchestration layer.

---

## Environment Variables

### MCP Server Variables (for Collibra authentication)

These variables are **owned by the MCP server** and used to authenticate with Collibra:

| Variable                | Required | Default | Description              |
| ----------------------- | -------- | ------- | ------------------------ |
| `COLLIBRA_URL`           | Yes      | –       | Collibra base URL        |
| `COLLIBRA_MCP_USERNAME`  | Yes      | –       | Service account username |
| `COLLIBRA_MCP_PASSWORD`  | Yes      | –       | Service account password |

### Agent/Client Variables

These variables are used by the **Governance Agent** (or any client) to connect to this MCP server:

| Variable                | Required | Default                    | Description           |
| ----------------------- | -------- | -------------------------- | --------------------- |
| `COLLIBRA_MCP_SERVER_URL` | No       | `http://localhost:8080/mcp` | Full MCP endpoint URL (include `/mcp` path). |

### MCP Server Configuration

| Variable                           | Required | Default            | Description              |
| ---------------------------------- | -------- | ------------------ | ------------------------ |
| `COLLIBRA_MCP_MODE`                | No       | `http`             | Server mode              |
| `COLLIBRA_MCP_HTTP_PORT`           | No       | `8080`             | HTTP port                |
| `COLLIBRA_MCP_API_SKIP_TLS_VERIFY` | No       | `false`            | Skip TLS verification    |
| `COLLIBRA_MCP_ENABLED_TOOLS`       | No       | –                  | Explicit tool allowlist  |
| `COLLIBRA_MCP_DISABLED_TOOLS`      | No       | Write ops disabled | Tool denylist            |

### Resource Limits (Docker Compose)

Automatically applied when using `docker-compose up`:

| Resource | Reserved | Limit | Description |
| -------- | -------- | ----- | ----------- |
| **CPU**  | 0.1 cores | 0.5 cores | 10-50% of 1 CPU core |
| **Memory** | 256MB | 512MB | Guaranteed minimum to maximum |

For Kubernetes, see `../k8s/mcp-deployment.yaml` (requests: 100m/256Mi, limits: 500m/512Mi).

---

## Security Model

* 🔒 Read-only by default
* 🔐 No secrets baked into images
* 🌐 Can run entirely in a **private network**
* 🧱 One exposed port
* 🩺 Healthcheck included
* 💪 Resource limits enforced (prevents resource exhaustion)

---

## Architecture (Simplified)

```
Agent / UI Application
        ↓
HTTP MCP Server (Docker)
        ↓
Collibra APIs (read-only)
```

> This server exposes governed metadata via the MCP protocol for integration into agent workflows and custom UIs.

---

## Summary

* ✅ Linux and macOS support
* ✅ Enterprise‑ready Docker image
* ✅ Read‑only governance metadata access
* ✅ Designed for private network hosting
* ✅ Ready for agent stack integration
* ✅ Production resource limits enforced

**Start with `just start`. Scale later without redesign.**

## Available Commands

All commands use `just`:

- `just help` - Show available commands
- `just setup` - Verify setup (checks for binary)
- `just build` - Build Docker image
- `just start` - Start MCP server
- `just stop` - Stop MCP server
- `just restart` - Restart MCP server
- `just status` - Show server status
- `just logs` - Show server logs (follow mode)
- `just test` - Test MCP server connection
- `just health` - Check server health
- `just clean` - Stop and remove containers
- `just rebuild` - Rebuild and restart server

> **Note**: Install `just` with `brew install just` (macOS) or `cargo install just` (Linux)