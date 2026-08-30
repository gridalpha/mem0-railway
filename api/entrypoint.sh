#!/bin/sh
# Boot the mem0 REST API: create its application database, run migrations, then
# serve. Everything here has to be idempotent — Railway re-runs it on every deploy.
set -eu

: "${PORT:=8000}"
: "${HISTORY_DB_PATH:=/app/history/history.db}"

mkdir -p "$(dirname "$HISTORY_DB_PATH")"

# mem0 builds its embedder and LLM clients while `main` is still being imported,
# and the shipped defaults are both OpenAI, so the server cannot start at all
# without a credential — openai>=3 raises on a missing key at construction. Say
# so in one line instead of leaving a forty-line traceback as the only clue.
if [ -z "${OPENAI_API_KEY:-}" ]; then
  echo "mem0: OPENAI_API_KEY is not set, and the server cannot start without it." >&2
  echo "      Any OpenAI-compatible endpoint works: point OPENAI_BASE_URL at it and" >&2
  echo "      set OPENAI_API_KEY to that endpoint's key. Anthropic and Gemini can be" >&2
  echo "      chosen afterwards from the dashboard's Configuration screen." >&2
  exit 1
fi

# mem0 keeps users, API keys and saved configuration in a database of its own.
# Upstream creates it from a docker-entrypoint-initdb.d hook, which a managed
# Postgres has no equivalent for, and a template deploy has no manual steps.
python /usr/local/bin/ensure_app_db.py

# Railway has no service ordering, so the database can still be booting.
migrated=0
attempt=1
while [ "$attempt" -le 30 ]; do
  if alembic upgrade head; then
    migrated=1
    break
  fi
  echo "mem0: alembic upgrade head failed (attempt ${attempt}/30), retrying in 5s" >&2
  attempt=$((attempt + 1))
  sleep 5
done
if [ "$migrated" -ne 1 ]; then
  echo "mem0: database migrations never completed" >&2
  exit 1
fi

# uvicorn binds a single IPv4 socket, which no Railway peer can reach. Relaying
# the IPv6 side of the same port keeps the dashboard's server-side calls on the
# private network while the health-check prober still gets its IPv4 listener.
socat "TCP6-LISTEN:${PORT},ipv6only=1,fork,reuseaddr" "TCP4:127.0.0.1:${PORT}" &

# --forwarded-allow-ips is what makes --proxy-headers do anything: without it
# uvicorn trusts 127.0.0.1 only, every request looks like plain HTTP from the
# edge, and the per-IP rate limit on /auth/login collapses into one bucket.
exec uvicorn main:app \
  --host 0.0.0.0 \
  --port "$PORT" \
  --proxy-headers \
  --forwarded-allow-ips '*'
