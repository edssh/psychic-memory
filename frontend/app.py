"""SpringExploit Console front-end.

Serves the static dashboard and proxies `/api/*` requests to the local Go
engine so the browser only needs to talk to one origin.
"""

from __future__ import annotations

import os
from pathlib import Path

import httpx
from fastapi import FastAPI, Request
from fastapi.responses import FileResponse, JSONResponse, Response
from fastapi.staticfiles import StaticFiles

BASE_DIR = Path(__file__).resolve().parent
STATIC_DIR = BASE_DIR / "static"

ENGINE_URL = os.getenv("ENGINE_URL", "http://127.0.0.1:8081").rstrip("/")
FRONTEND_HOST = os.getenv("FRONTEND_HOST", "127.0.0.1")
FRONTEND_PORT = int(os.getenv("FRONTEND_PORT", "8080"))

app = FastAPI(
    title="SpringExploit Console",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)

app.mount("/static", StaticFiles(directory=str(STATIC_DIR)), name="static")

_client = httpx.AsyncClient(
    base_url=ENGINE_URL,
    timeout=httpx.Timeout(30.0, connect=3.0),
)


@app.get("/")
async def index() -> FileResponse:
    return FileResponse(
        STATIC_DIR / "index.html",
        headers={"Cache-Control": "no-cache"},
    )


@app.api_route("/api/{api_path:path}", methods=["GET", "POST", "DELETE"])
async def proxy_api(api_path: str, request: Request) -> Response:
    body = await request.body()
    headers = {}
    content_type = request.headers.get("content-type")
    if content_type:
        headers["content-type"] = content_type

    try:
        upstream = await _client.request(
            request.method,
            f"/api/{api_path}",
            params=list(request.query_params.multi_items()),
            content=body,
            headers=headers,
        )
    except httpx.RequestError:
        return JSONResponse(
            {
                "error": (
                    f"Scan engine is unreachable at {ENGINE_URL}. "
                    "Start the Go engine and try again."
                )
            },
            status_code=503,
        )

    passthrough = {}
    for key in ("content-type", "content-disposition"):
        value = upstream.headers.get(key)
        if value:
            passthrough[key] = value

    return Response(
        content=upstream.content,
        status_code=upstream.status_code,
        headers=passthrough,
    )


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(app, host=FRONTEND_HOST, port=FRONTEND_PORT, log_level="info")
