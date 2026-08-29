# syntax=docker/dockerfile:1.7
# Multi-stage, least-privilege, reproducible.
# Base: node:22 LTS Alpine (espree requires ^18.18 || ^20.9 || >=21.1 — 22 is current LTS).
# Blast radius: single binary; no secrets baked. Reversible: image tag immutable.

ARG NODE_VERSION=22.17.0

# ---- deps stage (cached) ----
FROM node:${NODE_VERSION}-alpine AS deps
WORKDIR /app
# Leverage layer cache: copy lockfile first
COPY package.json package-lock.json ./
# npm ci = deterministic, fails on lockfile drift (supply-chain gate)
RUN npm ci --omit=dev --ignore-scripts && npm cache clean --force

# ---- runtime stage ----
FROM node:${NODE_VERSION}-alpine AS runtime
WORKDIR /app
LABEL org.opencontainers.image.source="https://github.com/Samuel-Ricardo/eslint-clone" \
      org.opencontainers.image.title="eslint-clone" \
      org.opencontainers.image.description="Pedagogical linter — ESM CLI" \
      org.opencontainers.image.licenses="MIT"

# Security: non-root, read-only FS friendly, no shell tricks
RUN addgroup -S appgroup && adduser -S appuser -G appgroup
# hadolint ignore=DL3018 — pin apk if you mirror; latest patch is intentional for CVE window
RUN apk add --no-cache tini

COPY --from=deps /app/node_modules ./node_modules
COPY src ./src
COPY package.json ./

# Ensure bin shebang resolves inside container
RUN chmod +x src/index.js && node --check src/index.js

USER appuser
ENTRYPOINT ["/sbin/tini", "--", "node", "src/index.js"]
# Default shows usage (fails fast with exit 1 via getFilePathFromCLI)
CMD ["--help"]

# Healthcheck not applicable (CLI, not daemon). For CI use:
#   docker run --rm -v $PWD:/work -w /work eslint-clone --file target/error.js

# Build & run:
#   docker build -t eslint-clone:1.0.0 .
#   docker run --rm -v %cd%:/work -w /work eslint-clone --file target/error.js
#   docker run --rm eslint-clone --help
