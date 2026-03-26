# Collibra MCP Server - Task runner using just

# Default recipe (show help)
default:
    @just --list

# Setup - verify Docker binary exists
setup:
    @echo "✅ Setup: Using environment variables (no .env file needed)"
    @echo "   Set COLLIBRA_URL, COLLIBRA_MCP_USERNAME, COLLIBRA_MCP_PASSWORD before running 'just start'"
    @if [ ! -f "mcp-binary/chip-0.0.19-linux-arm64" ] && [ ! -f "mcp-binary/chip-0.0.19-linux-amd64" ]; then \
        echo "⚠️  No Linux binary found in mcp-binary/"; \
        echo "   Auto-downloading the correct binary for your architecture..."; \
        if [ -f "scripts/download-binary.sh" ]; then \
            ./scripts/download-binary.sh || (echo "❌ Auto-download failed. Please download manually:"; \
            echo "   https://github.com/collibra/chip/releases"; \
            echo "   Place chip-0.0.19-linux-arm64 or chip-0.0.19-linux-amd64 in mcp-binary/"; \
            exit 1); \
        else \
            echo "⚠️  download-binary.sh not found. Please download manually:"; \
            echo "   https://github.com/collibra/chip/releases"; \
            echo "   Place chip-0.0.19-linux-arm64 or chip-0.0.19-linux-amd64 in mcp-binary/"; \
        fi; \
    else \
        echo "✅ Linux binary found"; \
    fi

# Build Docker image
build: setup
    @echo "📦 Building Docker image..."
    docker-compose build

# Start server
start: setup
    @if [ -z "$$COLLIBRA_URL" ]; then \
        echo "❌ Error: COLLIBRA_URL environment variable is required"; \
        echo "   Set it with: export COLLIBRA_URL=\"https://your-instance.collibra.com\""; \
        exit 1; \
    fi
    @if [ -z "$$COLLIBRA_MCP_USERNAME" ]; then \
        echo "⚠️  Warning: COLLIBRA_MCP_USERNAME not set - service may not authenticate properly"; \
    fi
    @if [ -z "$$COLLIBRA_MCP_PASSWORD" ]; then \
        echo "⚠️  Warning: COLLIBRA_MCP_PASSWORD not set - service may not authenticate properly"; \
    fi
    @echo "🚀 Starting MCP server..."
    docker-compose up -d

# Stop server
stop:
    @echo "🛑 Stopping MCP server..."
    docker-compose down

# Restart server
restart: stop start

# Show status
status:
    @echo "📊 Server Status:"
    @docker-compose ps
    @echo ""
    @if docker-compose ps | grep -q "Up"; then \
        echo "🌐 MCP Server URL: http://127.0.0.1:8080/mcp"; \
    fi

# Show logs
logs:
    docker-compose logs -f mcp-server

# Test server connection
test:
    @echo "🧪 Testing MCP server..."
    @if ! docker-compose ps | grep -q "Up"; then \
        echo "❌ Server container is not running"; \
        echo "Run 'just start' to start the server"; \
        exit 1; \
    fi
    @echo "✅ Server container is running"
    @echo "Testing MCP protocol..."
    @RESPONSE=$$(docker exec collibra-mcp-server curl -s -X POST http://localhost:8080/mcp \
        -H "Content-Type: application/json" \
        -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}' 2>&1 | grep -o '"serverInfo"' || echo ""); \
    if [ -n "$$RESPONSE" ]; then \
        SERVER_NAME=$$(docker exec collibra-mcp-server curl -s -X POST http://localhost:8080/mcp \
            -H "Content-Type: application/json" \
            -d '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"1.0"}}}' 2>&1 | grep -o '"name":"[^"]*"' | head -1 | cut -d'"' -f4 || echo ""); \
        echo "✅ MCP protocol is working correctly"; \
        if [ -n "$$SERVER_NAME" ]; then \
            echo "   Server: $$SERVER_NAME"; \
        fi; \
    else \
        echo "⚠️  Server is running but MCP protocol test inconclusive"; \
        echo "   Check logs with: just logs"; \
    fi

# Health check
health:
    @echo "🏥 Health Check:"
    @docker-compose ps
    @echo ""
    @if docker-compose ps | grep -q "Up"; then \
        echo "Testing connectivity..."; \
        if curl -s http://127.0.0.1:8080/mcp > /dev/null 2>&1; then \
            echo "✅ Server is healthy and responding"; \
        else \
            echo "⚠️  Server container is up but not responding"; \
            echo "Check logs with: just logs"; \
        fi; \
    else \
        echo "❌ Server is not running"; \
        echo "Start it with: just start"; \
    fi

# Clean - stop and remove containers
clean:
    @echo "🧹 Cleaning up..."
    docker-compose down
    @echo "✅ Cleanup complete"

# Rebuild - clean build and restart
rebuild: clean build start

# Help - show available commands
help:
    @echo "Collibra MCP Server - Automation Commands"
    @echo ""
    @echo "Setup & Configuration:"
    @echo "  just setup          - Verify setup (checks for binary, no .env needed)"
    @echo "  just build          - Build Docker image"
    @echo ""
    @echo "Server Management:"
    @echo "  just start          - Start MCP server"
    @echo "  just stop           - Stop MCP server"
    @echo "  just restart        - Restart MCP server"
    @echo "  just status         - Show server status"
    @echo "  just logs           - Show server logs (follow mode)"
    @echo ""
    @echo "Testing & Verification:"
    @echo "  just test           - Test MCP server connection"
    @echo "  just health         - Check server health"
    @echo ""
    @echo "Maintenance:"
    @echo "  just clean          - Stop and remove containers"
    @echo "  just rebuild        - Rebuild and restart server"
    @echo ""
    @echo "Quick Start:"
    @echo "  just start          - Start server (includes setup automatically)"
    @echo "  just help           - Show this help message"
