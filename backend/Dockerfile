# syntax=docker/dockerfile:1.7
# Multi-stage production build for Elixir/Phoenix backend

# ──────────────────────────────────────────────────────────────────────────────
# Stage 1: Build
# ──────────────────────────────────────────────────────────────────────────────
FROM elixir:1.16-alpine AS builder

RUN apk add --no-cache build-base git

ENV MIX_ENV=prod

WORKDIR /app

# Install hex + rebar
RUN mix local.hex --force && mix local.rebar --force

# Cache deps
COPY mix.exs mix.lock ./
RUN mix deps.get --only prod

COPY config/config.exs config/prod.exs config/runtime.exs ./config/
RUN mix deps.compile

# Compile app
COPY lib ./lib
COPY priv ./priv
RUN mix compile

# Build release
RUN mix release

# ──────────────────────────────────────────────────────────────────────────────
# Stage 2: Runtime
# ──────────────────────────────────────────────────────────────────────────────
FROM alpine:3.20 AS runtime

RUN apk add --no-cache libstdc++ openssl ncurses-libs

ENV MIX_ENV=prod \
    PORT=4000 \
    HOME=/app

RUN addgroup -S routemind && adduser -S -G routemind routemind
WORKDIR /app
RUN chown routemind:routemind /app

COPY --from=builder --chown=routemind:routemind /app/_build/prod/rel/routemind ./

USER routemind

EXPOSE 4000

# Health check
HEALTHCHECK --interval=15s --timeout=5s --start-period=30s --retries=3 \
  CMD wget -qO- http://localhost:4000/api/v1/health || exit 1

CMD ["bin/routemind", "start"]
