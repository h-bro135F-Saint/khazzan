from contextlib import asynccontextmanager

from fastapi import APIRouter, FastAPI

from khazzan import auth, db, errors, reports, routes, team


@asynccontextmanager
async def lifespan(_: FastAPI):
    yield
    if db.pool.cache_info().currsize:
        db.pool().close()
        db.pool.cache_clear()


app = FastAPI(
    lifespan=lifespan,
    title="Khazzan API", version="0.1.0",
    docs_url="/api/v1/docs", openapi_url="/api/v1/openapi.json", redoc_url=None,
)
errors.install(app)

v1 = APIRouter(prefix="/api/v1")
v1.include_router(auth.router)
v1.include_router(routes.router)
v1.include_router(reports.router)
v1.include_router(team.router)


@v1.get("/health", tags=["Service"])
def health() -> dict:
    with db.as_api() as conn:
        conn.execute("select 1")
    return {"ok": True}


app.include_router(v1)
