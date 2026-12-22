#!/usr/bin/env bash
# Render build script for AttendAlert Django backend.
set -o errexit

python -m pip install --upgrade pip
python -m pip install -r requirements.txt

python manage.py collectstatic --noinput

# Run database migrations once during the single-process build step (never inside
# multi-worker gunicorn startup). If using Render's paid preDeployCommand instead,
# set RUN_MIGRATIONS_ON_BUILD=0 in Render environment variables.
if [ "${RUN_MIGRATIONS_ON_BUILD:-1}" = "1" ]; then
  python manage.py migrate --noinput
fi
