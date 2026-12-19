import asyncio
from contextlib import asynccontextmanager
from fastapi import FastAPI

from app.api.routes import graph, health, assistant, curation
from app.services.worker import run_forever

@asynccontextmanager
async def lifespan(app: FastAPI):
    worker = asyncio.create_task(run_forever())
    try:
        yield
    finally:
        worker.cancel()
        try:
            await worker
        except asyncio.CancelledError:
            pass


app = FastAPI(
    title="AI Knowledge Service",
    lifespan=lifespan,
    version="0.1.0",
    description="Knowledge Graph demo, permission-aware keyword search and provider-backed AI suggestions.",
)
app.include_router(health.router, prefix="/api/v1")
app.include_router(graph.router, prefix="/api/v1")

app.include_router(assistant.router, prefix="/api/v1")
app.include_router(curation.router, prefix="/api/v1")
