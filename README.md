# mem0 on Railway

Deployment sources for the self-hosted [mem0](https://github.com/mem0ai/mem0)
memory layer — the FastAPI REST server and its Next.js dashboard — built from
upstream's tagged source, which publishes no current image for either half.

Two services build from this one repository:

| Service | `RAILWAY_DOCKERFILE_PATH` | Port | Public |
|---|---|---|---|
| `mem0-api` | `api/Dockerfile` | 8000 | yes — this is the memory API clients call |
| `mem0-dashboard` | `dashboard/Dockerfile` | 3000 | yes — admin UI and setup wizard |

Both take a `MEM0_REF` build argument (default `v2.0.19`) naming the
`mem0ai/mem0` release tag to build. Keep the two in step; they are released
together. Railway passes service variables through as build arguments, so
setting `MEM0_REF` on both services moves the deployment to a newer release.

## What the images add

- **`api/entrypoint.sh`** creates mem0's application database (`APP_DB_NAME`,
  default `mem0_app`) — upstream does this from a `docker-entrypoint-initdb.d`
  hook that a managed Postgres has no equivalent for — runs `alembic upgrade
  head` with a bounded retry, then serves uvicorn with proxy headers trusted so
  the per-IP rate limit on `/auth/login` sees the real client. A `socat` relay
  carries the IPv6 half of the listening port, which uvicorn's IPv4-only socket
  does not, so peers on Railway's private network can reach it.
- **`dashboard/entrypoint.sh`** swaps the `NEXT_PUBLIC_*` placeholders baked
  into the prebuilt bundle for the container's real values, and refuses to start
  if `NEXT_PUBLIC_API_URL` has no host — a dangling Railway reference would
  otherwise bake `https://` into the bundle behind a green container.

## Configuration

`mem0-api` reads `POSTGRES_HOST`/`PORT`/`DB`/`USER`/`PASSWORD`,
`POSTGRES_COLLECTION_NAME`, `APP_DB_NAME`, `JWT_SECRET`, `DASHBOARD_URL` (the
dashboard's public origin — it is the API's CORS allow-list) and
`HISTORY_DB_PATH` on a volume. `mem0-dashboard` reads `NEXT_PUBLIC_API_URL`,
`API_INTERNAL_URL`, `DASHBOARD_URL` and `NEXT_PUBLIC_INSTANCE_NAME`.

Memory extraction and embedding call an LLM provider: set `OPENAI_API_KEY`
(or `ANTHROPIC_API_KEY` / `GOOGLE_API_KEY`, selected from the dashboard's
Configuration screen), or point `OPENAI_BASE_URL` at any OpenAI-compatible
endpoint. Everything else — accounts, API keys, the request log — works without
one.

Upstream is Apache-2.0. Nothing here is a fork: both images build upstream's
own source at a release tag.
