# SPDX-License-Identifier: AGPL-3.0-only
FROM golang:1.25.8-bookworm AS build
WORKDIR /work
RUN apt-get update && apt-get install -y --no-install-recommends unzip
ENV CGO_ENABLED=0 GOWORK=off
COPY Scripts/prepare.sh Scripts/
COPY Engine/ Engine/
RUN bash Scripts/prepare.sh && cd .build/upstream/github.com/iyear/tdl@v0.20.4 && \
    go build -trimpath -mod=readonly -buildvcs=false -ldflags="-s -w" -o /engine . && \
    go list -deps -f '{{if .Module}}{{.Module.Dir}}{{end}}' . | sort -u > /modules && \
    cp /usr/local/go/LICENSE /licenses && while read -r mod; do \
    echo >> /licenses; basename "$mod" >> /licenses; \
    find "$mod" -maxdepth 1 -type f \( -iname 'licen*' -o -iname 'copying*' -o -iname 'notice*' -o -iname 'copyright*' \) -exec cat {} \; >> /licenses; done < /modules
COPY Container/ Container/
RUN cd Container && go test ./... && go build -trimpath -buildvcs=false -ldflags="-s -w" -o /linkport . && mkdir -m 700 /data && touch /data/.linkport
FROM scratch
LABEL org.opencontainers.image.source="https://github.com/M0Yi/LinkPort" org.opencontainers.image.licenses="AGPL-3.0-only" org.opencontainers.image.version="1.2.0"
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /engine /linkport /licenses /
COPY LICENSE NOTICE.md /
COPY --from=build --chown=10001:10001 /data /data
ENV HOME=/data
WORKDIR /data
USER 10001:10001
EXPOSE 18788 18789
VOLUME ["/data"]
HEALTHCHECK --interval=30s --timeout=5s CMD ["/linkport","health"]
ENTRYPOINT ["/linkport"]
