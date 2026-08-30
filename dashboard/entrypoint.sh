#!/bin/sh
# Substitute the NEXT_PUBLIC_* placeholders baked into the prebuilt bundle with
# this container's real values, then start the Next.js standalone server.
set -eu

cd /app

url_host() {
  printf '%s' "${1:-}" \
    | sed -e 's|^[a-zA-Z][a-zA-Z0-9+.-]*://||' -e 's|[/?#].*$||' -e 's|^[^@]*@||' -e 's|:[0-9]*$||'
}

# The browser calls the API cross-origin with a bearer token, so this must be the
# API service's own public origin. A dangling `${{svc.RAILWAY_PUBLIC_DOMAIN}}`
# reference renders to an empty string, leaving a hostless `https://` that would
# bake into the bundle and break every request behind a green container — fail
# the deployment instead, and let Railway retry once the reference resolves.
if [ "${NEXT_PUBLIC_API_URL:-}" = "NEXT_PUBLIC_API_URL" ] || [ -z "$(url_host "${NEXT_PUBLIC_API_URL:-}")" ]; then
  echo "mem0-dashboard: NEXT_PUBLIC_API_URL must be the mem0 API's public origin," >&2
  echo "                e.g. https://\${{mem0-api.RAILWAY_PUBLIC_DOMAIN}}." >&2
  echo "                Got: '${NEXT_PUBLIC_API_URL:-}'" >&2
  exit 1
fi

# Server-side calls (the refresh-token route) prefer the private network.
# RAILWAY_PRIVATE_DOMAIN is empty until the target owns a deployment, which on a
# template's first boot leaves a bare `http://:8000`; fall back to the public
# origin, which is already validated above.
if [ -z "$(url_host "${API_INTERNAL_URL:-}")" ]; then
  API_INTERNAL_URL="$NEXT_PUBLIC_API_URL"
  export API_INTERNAL_URL
  echo "mem0-dashboard: API_INTERNAL_URL unresolved, using ${API_INTERNAL_URL}"
fi

# Each placeholder is declared in the Dockerfile as `ENV NAME=NAME`, so Next
# inlined the literal name. static/media is skipped: it holds fonts and images
# that never carry a placeholder and that sed would only risk rewriting.
printenv | { grep '^NEXT_PUBLIC_' || true; } | while IFS='=' read -r key value; do
  escaped=$(printf '%s' "$value" | sed -e 's/[\\&|]/\\&/g')
  find .next/ -type f -not -path '.next/static/media/*' -exec sed -i "s|$key|$escaped|g" {} +
done

if grep -rqs 'NEXT_PUBLIC_API_URL' .next/ 2>/dev/null; then
  echo "mem0-dashboard: NEXT_PUBLIC_API_URL placeholder survived the rewrite" >&2
  exit 1
fi

echo "mem0-dashboard: API origin ${NEXT_PUBLIC_API_URL}, server-side ${API_INTERNAL_URL:-unset}"

exec "$@"
