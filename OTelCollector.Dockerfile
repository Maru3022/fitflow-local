# syntax=docker/dockerfile:1.7
FROM golang:1.27.5-alpine3.24 AS build

RUN apk add --no-cache git
RUN go install go.opentelemetry.io/collector/cmd/builder@v0.167.0

WORKDIR /src
COPY otel-collector-builder.yaml ./builder.yaml

RUN --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    /go/bin/builder --config=builder.yaml

WORKDIR /src/_build
RUN --mount=type=cache,target=/root/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    go mod edit -require=golang.org/x/net@v0.64.0 \
    && go mod tidy \
    && CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags="-s -w" -o /otelcol .

FROM alpine:3.24.2
RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates \
    && addgroup -S -g 10001 otelcol \
    && adduser -S -D -H -u 10001 -G otelcol otelcol

WORKDIR /app
COPY --from=build --chown=10001:10001 /otelcol /usr/local/bin/otelcol

USER 10001:10001
EXPOSE 4317 4318 13133
ENTRYPOINT ["/usr/local/bin/otelcol"]
CMD ["--config=/etc/otelcol-contrib/config.yaml"]
