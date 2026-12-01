"""Minimal remote MCP server for Kingwork (Streamable HTTP)."""

from __future__ import annotations

import os
import secrets
from datetime import datetime, timezone
from typing import Any

import uvicorn
from mcp.server.mcpserver import MCPServer
from starlette.applications import Starlette
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.requests import Request
from starlette.responses import JSONResponse, Response
from starlette.routing import Route
from starlette.types import ASGIApp

HOST = os.getenv("MCP_HOST", "0.0.0.0")
PORT = int(os.getenv("MCP_PORT", "3100"))
MCP_PATH = "/mcp"


def _require_auth_token() -> str:
    token = os.getenv("MCP_AUTH_TOKEN", "").strip()
    if not token:
        raise RuntimeError(
            "MCP_AUTH_TOKEN is required. Set it to a non-empty shared secret."
        )
    return token


mcp = MCPServer(
    "kingwork-mcp",
    instructions="Minimal remote MCP server for Kingwork client integration.",
    version="0.1.0",
)


@mcp.tool()
def ping() -> dict[str, Any]:
    """Health/liveness probe. Returns pong and a UTC timestamp."""
    return {
        "message": "pong",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }


@mcp.tool()
def echo(text: str) -> str:
    """Echo the given text back unchanged."""
    return text


class BearerAuthMiddleware(BaseHTTPMiddleware):
    """Require Authorization: Bearer <MCP_AUTH_TOKEN> for MCP routes."""

    def __init__(self, app: ASGIApp, token: str, protected_prefix: str = MCP_PATH) -> None:
        super().__init__(app)
        self._token = token
        self._protected_prefix = protected_prefix.rstrip("/") or "/"

    async def dispatch(
        self, request: Request, call_next: RequestResponseEndpoint
    ) -> Response:
        path = request.url.path
        if path == self._protected_prefix or path.startswith(self._protected_prefix + "/"):
            header = request.headers.get("authorization", "")
            scheme, _, value = header.partition(" ")
            if scheme.lower() != "bearer" or not value:
                return JSONResponse(
                    {
                        "error": "unauthorized",
                        "detail": "Missing or invalid Authorization header",
                    },
                    status_code=401,
                    headers={"WWW-Authenticate": "Bearer"},
                )
            if not secrets.compare_digest(value, self._token):
                return JSONResponse(
                    {"error": "unauthorized", "detail": "Invalid token"},
                    status_code=401,
                    headers={"WWW-Authenticate": "Bearer"},
                )
        return await call_next(request)


async def health(_: Request) -> JSONResponse:
    return JSONResponse({"status": "ok"})


def create_app() -> Starlette:
    token = _require_auth_token()

    # Streamable HTTP is the recommended remote transport.
    # stateless_http + json_response keep the server easy to put behind a reverse proxy.
    app = mcp.streamable_http_app(
        streamable_http_path=MCP_PATH,
        host=HOST,
        stateless_http=True,
        json_response=True,
    )
    app.routes.append(Route("/health", health, methods=["GET"]))
    app.add_middleware(BearerAuthMiddleware, token=token, protected_prefix=MCP_PATH)
    return app


app = create_app()


def main() -> None:
    uvicorn.run(app, host=HOST, port=PORT, log_level="info")


if __name__ == "__main__":
    main()
