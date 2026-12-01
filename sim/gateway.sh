#!/usr/bin/env bash
# Restart the local gateway. Log: sim/out/gateway.log
cd "$(dirname "$0")/.."; mkdir -p sim/out
p=$(netstat -ano | grep -E '127.0.0.1:8080 .*LISTENING' | awk '{print $5}' | head -1); [ -n "$p" ] && taskkill //F //PID "$p" >/dev/null 2>&1
cd services/gateway; DEV_MODE=1 PYTHONIOENCODING=utf-8 nohup ../../.venv/Scripts/python.exe -m uvicorn vaakku_gateway.main:app --port 8080 --log-level warning > ../../sim/out/gateway.log 2>&1 &
for i in $(seq 1 40); do curl -sf http://127.0.0.1:8080/api/health >/dev/null && echo gateway up && exit 0; read -t 1 < <(:) ; powershell -NoProfile -Command "Start-Sleep 1"; done; echo gateway failed; tail -5 ../../sim/out/gateway.log; exit 1
