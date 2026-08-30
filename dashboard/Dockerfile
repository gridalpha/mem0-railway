# mem0 self-hosted dashboard (Next.js) for Railway.
#
# Upstream publishes no image for it, so the tagged source is built here. Keep
# MEM0_REF in step with the API service — the dashboard talks to that API's
# routes and the two are released together.
FROM node:20-alpine AS base
RUN apk add --no-cache libc6-compat
WORKDIR /app

FROM base AS source
ARG MEM0_REF=v2.0.19
RUN apk add --no-cache curl tar
RUN set -eux; \
    curl -fsSL "https://codeload.github.com/mem0ai/mem0/tar.gz/refs/tags/${MEM0_REF}" -o /tmp/mem0.tar.gz \
      || curl -fsSL "https://codeload.github.com/mem0ai/mem0/tar.gz/${MEM0_REF}" -o /tmp/mem0.tar.gz; \
    tar -xzf /tmp/mem0.tar.gz -C /tmp; \
    d="$(find /tmp -maxdepth 1 -type d -name 'mem0-*' | head -n1)"; \
    test -f "$d/server/dashboard/package.json"; \
    mkdir -p /src; \
    cp -a "$d/server/dashboard/." /src/; \
    rm -rf /tmp/mem0.tar.gz "$d" /src/node_modules /src/.next

FROM base AS builder
WORKDIR /app
COPY --from=source /src ./
ENV NEXT_TELEMETRY_DISABLED=1
# Next inlines NEXT_PUBLIC_* at build time, and the public domains do not exist
# when the image is built. Bake the literal names and swap them for the
# container's real values in the entrypoint.
ENV NEXT_PUBLIC_API_URL=NEXT_PUBLIC_API_URL
ENV NEXT_PUBLIC_INSTANCE_NAME=NEXT_PUBLIC_INSTANCE_NAME
RUN corepack enable pnpm && pnpm install --frozen-lockfile && pnpm run build

FROM base AS runner
WORKDIR /app

ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0

RUN addgroup --system --gid 1001 nodejs && \
    adduser --system --uid 1001 nextjs

COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static
COPY --chown=nextjs:nodejs dashboard/entrypoint.sh /home/nextjs/entrypoint.sh
RUN chmod +x /home/nextjs/entrypoint.sh && sh -n /home/nextjs/entrypoint.sh

USER nextjs

EXPOSE 3000

ENTRYPOINT ["/home/nextjs/entrypoint.sh"]
CMD ["node", "server.js"]
