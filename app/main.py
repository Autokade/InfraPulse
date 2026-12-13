"""InfraPulse demo API: a tiny items service with health checks and Prometheus metrics."""
import os
import time
from contextlib import asynccontextmanager

import psycopg
from fastapi import FastAPI, HTTPException, Request, Response
from fastapi.responses import JSONResponse
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest
from psycopg_pool import ConnectionPool, PoolTimeout
from pydantic import BaseModel, Field

DATABASE_URL = os.environ["DATABASE_URL"]

# Small pool: the app VM has 1 GB RAM and Postgres allows few connections
# timeout=2: fail fast when the DB is down instead of holding a worker thread for 30 s
# (chaos experiment 1 showed 30 s waits exhaust the threadpool, ADR 0011)
pool = ConnectionPool(DATABASE_URL, min_size=1, max_size=5, open=False, timeout=2)

# RED metrics: Rate, Errors (via status label), Duration
REQUESTS = Counter(
    "http_requests_total", "HTTP requests handled", ["method", "route", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["method", "route", "status"]
)


@asynccontextmanager
async def lifespan(app: FastAPI):
    pool.open(wait=True, timeout=30)
    with pool.connection() as conn:
        conn.execute(
            """CREATE TABLE IF NOT EXISTS items (
                   id         SERIAL PRIMARY KEY,
                   name       TEXT NOT NULL,
                   created_at TIMESTAMPTZ NOT NULL DEFAULT now()
               )"""
        )
    yield
    pool.close()


app = FastAPI(title="InfraPulse API", lifespan=lifespan)


@app.exception_handler(PoolTimeout)
@app.exception_handler(psycopg.OperationalError)
async def database_unavailable(request: Request, exc: Exception):
    return JSONResponse(status_code=503, content={"detail": "database unavailable"})


@app.middleware("http")
async def record_metrics(request: Request, call_next):
    start = time.perf_counter()
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        return response
    finally:
        # Label by route TEMPLATE (/items/{id}), never the raw path: raw paths
        # would create a new time series per URL and blow up Prometheus memory
        route = request.scope.get("route")
        path = route.path if route else "unmatched"
        LATENCY.labels(request.method, path, str(status)).observe(time.perf_counter() - start)
        REQUESTS.labels(request.method, path, str(status)).inc()


class ItemIn(BaseModel):
    name: str = Field(min_length=1, max_length=200)


@app.get("/healthz")
async def healthz():
    """Liveness: the process is up. Never touches the database."""
    return {"status": "ok", "version": os.environ.get("APP_VERSION", "dev")}


@app.get("/readyz")
def readyz():
    """Readiness: can we actually serve requests (database reachable)?"""
    try:
        with pool.connection(timeout=2) as conn:
            conn.execute("SELECT 1")
    except Exception:
        raise HTTPException(status_code=503, detail="database unavailable")
    return {"status": "ready"}


@app.get("/items")
def list_items():
    with pool.connection() as conn:
        rows = conn.execute(
            "SELECT id, name, created_at FROM items ORDER BY id DESC LIMIT 100"
        ).fetchall()
    return [{"id": r[0], "name": r[1], "created_at": r[2].isoformat()} for r in rows]


@app.post("/items", status_code=201)
def create_item(item: ItemIn):
    with pool.connection() as conn:
        row = conn.execute(
            "INSERT INTO items (name) VALUES (%s) RETURNING id, created_at",
            (item.name,),
        ).fetchone()
    return {"id": row[0], "name": item.name, "created_at": row[1].isoformat()}


@app.get("/metrics")
async def metrics():
    return Response(generate_latest(), media_type=CONTENT_TYPE_LATEST)
