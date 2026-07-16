#!/bin/bash
# Starts the AmanaERP API. All configuration comes from api/.env
pkill -f "ts-node src/main" 2>/dev/null
sleep 1
cd "$(dirname "$0")"
setsid nohup npx ts-node src/main.ts > /tmp/api.log 2>&1 < /dev/null &
echo "API starting (pid $!) — config from .env, log: /tmp/api.log"
