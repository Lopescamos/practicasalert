from fastapi import FastAPI

app = FastAPI(title="Filter Service")


@app.get("/health")
async def health() -> dict[str, str]:
    return {"status": "ok"}
