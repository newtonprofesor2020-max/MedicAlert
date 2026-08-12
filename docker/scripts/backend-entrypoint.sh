#!/usr/bin/env sh
set -eu
MODE="${1:-api}"

if [ "$MODE" = "api" ]; then
  alembic upgrade head
  if [ "${APP_ENV:-development}" = "development" ]; then
    python -m app.scripts.seed
  fi
  exec uvicorn app.main:app --host 0.0.0.0 --port 8000
fi

if [ "$MODE" = "worker" ]; then
  exec celery -A app.workers.celery_app:celery_app worker --loglevel=INFO
fi

if [ "$MODE" = "beat" ]; then
  exec celery -A app.workers.celery_app:celery_app beat --loglevel=INFO
fi

echo "Unknown mode: $MODE" >&2
exit 1
