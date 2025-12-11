# syntax=docker/dockerfile:1.7
# Multi-stage production build for Python optimizer service

# ──────────────────────────────────────────────────────────────────────────────
# Stage 1: Build / install dependencies
# ──────────────────────────────────────────────────────────────────────────────
FROM python:3.11-slim AS builder

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ──────────────────────────────────────────────────────────────────────────────
# Stage 2: Runtime (slim — no build tools)
# ──────────────────────────────────────────────────────────────────────────────
FROM python:3.11-slim AS runtime

RUN useradd -m -u 1001 optimizer

WORKDIR /app

COPY --from=builder /install /usr/local
COPY app ./app

USER optimizer

ENV PORT=8000 \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1

EXPOSE 8000

HEALTHCHECK --interval=15s --timeout=5s --start-period=20s --retries=3 \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://localhost:8000/health')"

CMD ["gunicorn", "app.main:app", \
     "--worker-class", "uvicorn.workers.UvicornWorker", \
     "--workers", "4", \
     "--bind", "0.0.0.0:8000", \
     "--access-logfile", "-", \
     "--error-logfile", "-", \
     "--timeout", "120"]
