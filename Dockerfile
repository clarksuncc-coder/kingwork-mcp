FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    MCP_HOST=0.0.0.0 \
    MCP_PORT=3100

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir \
    -i https://mirrors.cloud.tencent.com/pypi/simple \
    --trusted-host mirrors.cloud.tencent.com \
    --default-timeout=120 \
    -r requirements.txt

COPY server ./server

EXPOSE 3100

# MCP_AUTH_TOKEN must be provided at runtime (compose / -e / secrets).
CMD ["python", "-m", "server.main"]
