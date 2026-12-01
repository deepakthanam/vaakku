FROM python:3.12-slim
WORKDIR /app
COPY services/gateway/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY packages/vaakku_core ./packages/vaakku_core
COPY agents ./agents
COPY services/gateway/vaakku_gateway ./vaakku_gateway
COPY services/worker/vaakku_worker ./vaakku_worker
RUN pip install --no-cache-dir --no-deps ./packages/vaakku_core ./agents && useradd -r vaakku
USER vaakku
ENV PYTHONUNBUFFERED=1 APP=vaakku_gateway.main:app
# One process: a session's state machine and audio buffers live in memory.
CMD exec uvicorn $APP --host 0.0.0.0 --port ${PORT:-8080} --ws-max-size 65536 --ws-ping-interval 20
