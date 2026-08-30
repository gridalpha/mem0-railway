# mem0 self-hosted REST API for Railway.
#
# Upstream publishes no current image for the self-hosted server — the only tag on
# Docker Hub (mem0/mem0-api-server:latest) predates the auth/dashboard rework and
# ships an unauthenticated server — so the tagged source is built here instead.
FROM python:3.12-slim

# Release tag of mem0ai/mem0 to build. Set this as a service variable to move the
# deployment to a newer release; Railway passes service variables as build args.
ARG MEM0_REF=v2.0.19

ENV PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PYTHONPATH=/app \
    HISTORY_DB_PATH=/app/history/history.db

WORKDIR /app

# libpq5: requirements.txt asks for plain `psycopg`, not `psycopg[binary]`, and
# the slim base ships no libpq at all — every import dies on "no pq wrapper
# available" at build time. socat relays the IPv6 half of the listening port:
# uvicorn's own socket is IPv4-only and Railway's private network routes IPv6
# between services.
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates curl libpq5 socat tini; \
    rm -rf /var/lib/apt/lists/*

RUN set -eux; \
    curl -fsSL "https://codeload.github.com/mem0ai/mem0/tar.gz/refs/tags/${MEM0_REF}" -o /tmp/mem0.tar.gz \
      || curl -fsSL "https://codeload.github.com/mem0ai/mem0/tar.gz/${MEM0_REF}" -o /tmp/mem0.tar.gz; \
    tar -xzf /tmp/mem0.tar.gz -C /tmp; \
    src="$(find /tmp -maxdepth 1 -type d -name 'mem0-*' | head -n1)"; \
    test -f "$src/server/main.py"; \
    cp -a "$src/server/." /app/; \
    rm -rf /tmp/mem0.tar.gz "$src"

# requirements.txt floats mem0ai at >=0.1.48; pin it to the same release as the
# server code so the two halves cannot drift apart on a rebuild.
RUN set -eux; \
    pip install --no-cache-dir -r requirements.txt; \
    case "$MEM0_REF" in \
      v[0-9]*) pip install --no-cache-dir "mem0ai==${MEM0_REF#v}" ;; \
    esac; \
    python -c "import mem0, fastapi, psycopg, alembic; print('mem0ai', mem0.__version__)"

COPY api/entrypoint.sh /usr/local/bin/mem0-entrypoint.sh
COPY api/ensure_app_db.py /usr/local/bin/ensure_app_db.py
RUN chmod +x /usr/local/bin/mem0-entrypoint.sh \
    && sh -n /usr/local/bin/mem0-entrypoint.sh \
    && python -m py_compile /usr/local/bin/ensure_app_db.py

EXPOSE 8000

CMD ["/usr/bin/tini", "-s", "--", "/usr/local/bin/mem0-entrypoint.sh"]
