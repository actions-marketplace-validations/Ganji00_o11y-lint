# syntax=docker/dockerfile:1
# Dependabot bumps these. Tags are for people, digests are what gets pulled.
FROM prom/prometheus:v3.17.0@sha256:a6f2ddb4d32d78318cb4b13444db5bc15121785be19b74599ae1067a9a20761c AS prometheus
FROM prom/alertmanager:v0.35.1@sha256:4e3d029e69c7f61dd53a2b31a3dc427a2b81736cffca185c0854075e07969e36 AS alertmanager
FROM grafana/loki:3.7.11@sha256:4c86f2ad5003304c8da84d29da2279b04eb999d716f8089c88e4fa4a44b0781e AS loki
FROM grafana/tempo:3.1.2@sha256:9864b014568ad47fb5e8aab0a7b177c93fd4c0de73d80b2d7375a17cf0b0a731 AS tempo
FROM grafana/pyroscope:2.5.1@sha256:ffa320ec820b7d0b3c4f043d50c322172a7efad3c66a2eb3e2b3d18b9f58ecbd AS pyroscope

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS base

# Debug symbols are over a quarter of these two. The AGPL binaries below stay unmodified.
FROM base AS stripped
# hadolint ignore=DL3018
RUN apk add --no-cache binutils
COPY --from=prometheus /bin/promtool /out/
COPY --from=alertmanager /bin/amtool /out/
RUN strip /out/promtool /out/amtool

FROM base AS runtime
LABEL org.opencontainers.image.title="o11y-lint" \
      org.opencontainers.image.description="Validate Prometheus, Alertmanager, Loki, Tempo and Pyroscope configs in CI with one image and one command" \
      org.opencontainers.image.source="https://github.com/Ganji00/o11y-lint" \
      org.opencontainers.image.licenses="Apache-2.0 AND AGPL-3.0-only"
COPY --from=stripped /out/promtool /usr/local/bin/
COPY --from=stripped /out/amtool /usr/local/bin/
COPY --from=loki /usr/bin/loki /usr/local/bin/
COPY --from=tempo /tempo /usr/local/bin/
COPY --from=pyroscope /usr/bin/pyroscope /usr/local/bin/
COPY licenses THIRD_PARTY.md /usr/share/doc/o11y-lint/
COPY bin/o11y-lint /usr/local/bin/
# Record exact versions next to the licenses, so the source of each binary is traceable.
RUN o11y-lint versions > /usr/share/doc/o11y-lint/VERSIONS
WORKDIR /work
USER 65534
ENTRYPOINT ["o11y-lint"]
CMD ["--help"]

# Tests run inside the real image: docker build --target test .
FROM runtime AS test
USER 0
# hadolint ignore=DL3018
RUN apk add --no-cache bats
COPY tests /work/tests
USER 65534
RUN bats tests/

FROM runtime
