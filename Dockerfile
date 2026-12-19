# Find eligible builder and runner images on Docker Hub. We use Ubuntu/Debian
# instead of Alpine to avoid DNS resolution issues in production.
#
# https://hub.docker.com/r/hexpm/elixir/tags?page=1&name=ubuntu
# https://hub.docker.com/_/ubuntu?tab=tags
#
# This file is based on these images:
#
#   - https://hub.docker.com/r/hexpm/elixir/tags - for the build image
#   - https://hub.docker.com/_/debian?tab=tags&page=1&name=bullseye-20250317-slim - for the release image
#   - Ex: hexpm/elixir:1.18.3-erlang-26.0.2-debian-bullseye-20250317-slim

ARG ELIXIR_VERSION
ARG ERLANG_VERSION
ARG UBUNTU_VERSION=resolute-20261123

ARG _REQUIRED="${ELIXIR_VERSION:?required}${ERLANG_VERSION:?required}"

ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION%-otp-*}-erlang-${ERLANG_VERSION}-ubuntu-${UBUNTU_VERSION}"
ARG RUNNER_IMAGE="ubuntu:${UBUNTU_VERSION}"

FROM ${BUILDER_IMAGE} AS builder

RUN apt-get update -y && apt-get install -y build-essential git npm \
    && apt-get clean && rm -f /var/lib/apt/lists/*_*

WORKDIR /app

RUN mix local.hex --force && \
    mix local.rebar --force

ENV MIX_ENV="prod"

COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# Copy compile-time config files before we compile dependencies
# to ensure any relevant config change will trigger the dependencies
# to be re-compiled.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

COPY priv priv
COPY lib lib
COPY README.md ./

RUN mix compile

# Changes to config/runtime.exs don't require recompiling the code.
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

FROM ${RUNNER_IMAGE}

RUN apt-get update -y && \
  DEBIAN_FRONTEND=noninteractive apt-get install -y libstdc++6 openssl libncurses6 locales ca-certificates tzdata wget curl gnupg git \
  && apt-get clean && rm -f /var/lib/apt/lists/*_*

RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen

ENV LANG="en_US.UTF-8"
ENV LANGUAGE="en_US:en"
ENV LC_ALL="en_US.UTF-8"

WORKDIR "/app"
RUN chown nobody /app

ENV MIX_ENV="prod"

# Fix ownership issues with mounted git repos
RUN git config --system --add safe.directory '*'
RUN git config --system user.email "scry@dupunkto.org"
RUN git config --system user.name "Scry"

# Only copy the final release from the build stage.
COPY --from=builder --chown=nobody:root /app/_build/${MIX_ENV}/rel/scry ./

USER nobody

CMD ["/app/bin/server"]
