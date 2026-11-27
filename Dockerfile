# SPDX-FileCopyrightText: 2026 Damián Búho <damian.buho@proton.me>
#
# SPDX-License-Identifier: MIT

ARG B19_UBUNTU_BASE_IMAGE=registry.invalid/b19/ubuntu:resolute
ARG B19_GO_BASE_IMAGE=registry.invalid/b19/go:latest
ARG B19_UBUNTU_SERIES=resolute

FROM ${B19_GO_BASE_IMAGE} AS doomsday-clock-exporter-builder

ARG B19_COLOR
ARG B19_FETCH_DOCKER_CACHE
ARG B19_FETCH_LOCAL_CACHE
ARG B19_OFFGRID_MODE
ARG B19_VERBOSITY
ARG LANG=""
ARG M6E_AI=N
ARG M6E_APT_CACHE_HOST=""
ARG M6E_APT_CACHE_PORT=""
ARG M6E_BUILD_DEBUG=""
ARG M6E_NEAR_CACHE_HOST=""
ARG M6E_NEAR_CACHE_PORT=""
ARG M6E_NEAR_CACHE_SCHEME=""
ARG M6E_PROJECT
ARG M6E_NAMESPACE
ARG M6E_VERSION
ARG TARGETARCH

COPY --chown=${B19_UID}:${B19_GID} .container/compile-go/           /
COPY --chown=${B19_UID}:${B19_GID} main.go leaders.go go.mod go.sum ${B19_HOME}/

USER 0

WORKDIR ${B19_HOME}

RUN --mount=type=bind,from=fetch,source=.,target=/fetch                                           \
    --mount=type=cache,target=${B19_DOWNLOAD_PATH},sharing=shared,uid=${B19_UID},gid=${B19_GID}   \
    --mount=type=cache,target=${GOCACHE},sharing=locked                                           \
    --mount=type=cache,target=${GOMODCACHE},sharing=locked                                        \
    --mount=type=cache,id=apt-cache-${B19_UBUNTU_SERIES}-${TARGETARCH},target=/var/cache/apt,sharing=shared     \
    --mount=type=cache,id=apt-lists-${B19_UBUNTU_SERIES}-${TARGETARCH},target=/var/lib/apt,sharing=shared       \
    --mount=type=tmpfs,target=${B19_TEMP_PATH}                                                                   \
    build-stage compile-go

# hadolint ignore=DL3066 # B19_UID comes from the root
USER ${B19_UID}

FROM ${B19_UBUNTU_BASE_IMAGE} AS doomsday-clock-exporter

ARG B19_COLOR
ARG B19_FETCH_DOCKER_CACHE
ARG B19_FETCH_LOCAL_CACHE
ARG B19_OFFGRID_MODE
ARG B19_VERBOSITY
ARG LANG=""
ARG M6E_AI=N
ARG M6E_APT_CACHE_HOST=""
ARG M6E_APT_CACHE_PORT=""
ARG M6E_BUILD_DEBUG=""
ARG M6E_NAMESPACE
ARG M6E_NEAR_CACHE_HOST=""
ARG M6E_NEAR_CACHE_PORT=""
ARG M6E_NEAR_CACHE_SCHEME=""
ARG M6E_PROJECT
ARG TARGETARCH

ENV DOOMSDAY_CLOCK_EXPORTER_CACHE_TTL=86400           \
    DOOMSDAY_CLOCK_EXPORTER_SCRAPE_INTERVAL=3600      \
    DOOMSDAY_CLOCK_EXPORTER_FETCH_TIMEOUT=30          \
    DOOMSDAY_CLOCK_EXPORTER_HTTP_PORT=8080            \
    DOOMSDAY_CLOCK_EXPORTER_LEADERS_URL=https://en.wikipedia.org/w/api.php \
    DOOMSDAY_CLOCK_EXPORTER_LEADERS_PAGE="List of states with nuclear weapons" \
    DOOMSDAY_CLOCK_EXPORTER_SCRAPE_URL=https://thebulletin.org/wp-json/wp/v2/pages/10305

COPY .container/base/build.d/ /build.d/
COPY --chown=${B19_UID}:${B19_GID} .container/base/deps/ /deps/
COPY --chown=${B19_UID}:${B19_GID} .container/base/etc/ /etc/
COPY .container/base/locale/ /locale/
COPY --from=doomsday-clock-exporter-builder /export /

USER 0

WORKDIR ${B19_HOME}

RUN --mount=type=bind,from=fetch,source=.,target=/fetch                                           \
    --mount=type=cache,target=${B19_DOWNLOAD_PATH},sharing=shared,uid=${B19_UID},gid=${B19_GID}   \
    --mount=type=cache,id=apt-cache-${B19_UBUNTU_SERIES}-${TARGETARCH},target=/var/cache/apt,sharing=shared     \
    --mount=type=cache,id=apt-lists-${B19_UBUNTU_SERIES}-${TARGETARCH},target=/var/lib/apt,sharing=shared       \
    --mount=type=tmpfs,target=${B19_TEMP_PATH}                                                                   \
    build-stage base

# hadolint ignore=DL3066 # B19_UID comes from the root
USER ${B19_UID}

COPY --chown=${B19_UID}:${B19_GID} .container/user/app/ /app/
COPY .container/user/bootstrap.d/ /bootstrap.d/
COPY .container/user/build.d/ /build.d/
COPY .container/user/command.d/ /command.d/
COPY --chown=${B19_UID}:${B19_GID} .container/user/deps/ /deps/
COPY .container/user/entrypoint.d/ /entrypoint.d/
COPY .container/user/healthcheck.d/ /healthcheck.d/
COPY --chown=${B19_UID}:${B19_GID} .container/user/test.d/ /test.d/

ARG M6E_VERSION
RUN --mount=type=bind,from=fetch,source=.,target=/fetch                                             \
    --mount=type=cache,target=${B19_DOWNLOAD_PATH},sharing=shared,uid=${B19_UID},gid=${B19_GID}     \
    --mount=type=tmpfs,target=${B19_TEMP_PATH}                                                      \
    build-stage user
ENV M6E_VERSION=${M6E_VERSION}

# ENTRYPOINT ["entrypoint.d"] is inherited
# HEALTHCHECK CMD ["healthcheck.d"] is inherited
# Don't use CMD ["sleep", "infinity"] here

# Enable Metrics Scraping by Prometheus Docker Discovery
LABEL prometheus.enabled=true
LABEL prometheus.port=${DOOMSDAY_CLOCK_EXPORTER_HTTP_PORT}

# Enable Traefik Docker Discovery
LABEL traefik.enable=true
LABEL traefik.http.routers.doomsday-clock-exporter.rule="Host(`doomsday-clock-exporter.docker.localhost`)"
LABEL traefik.http.routers.doomsday-clock-exporter.entrypoints=web,websecure
LABEL traefik.http.routers.doomsday-clock-exporter.middlewares=redirect-to-https@file
LABEL traefik.http.services.doomsday-clock-exporter.loadbalancer.server.port=${DOOMSDAY_CLOCK_EXPORTER_HTTP_PORT}
