FROM golang:1.27.5-alpine3.24@sha256:f1ef89abc78421e7cf93adc301a92692c46fa5e082b4fdc5b6ca3088661ead33 AS builder

RUN apk add --no-cache ca-certificates git
RUN go install go.opentelemetry.io/collector/cmd/builder@v0.166.0

WORKDIR /workspace
COPY otel-collector-builder.yaml ./builder-config.yaml
RUN /go/bin/builder --config=./builder-config.yaml --skip-compilation

WORKDIR /workspace/dist
ARG TARGETOS=linux
ARG TARGETARCH=amd64
RUN go mod edit -require=golang.org/x/net@v0.64.0 \
    && go mod tidy \
    && CGO_ENABLED=0 GOOS=${TARGETOS} GOARCH=${TARGETARCH} \
       go build -trimpath -buildvcs=false -ldflags="-s -w" -o /out/otelcol .

FROM alpine:3.24.2
RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates \
    && addgroup -S -g 10001 otelcol \
    && adduser -S -D -H -u 10001 -G otelcol otelcol
WORKDIR /etc/otelcol
COPY --from=builder --chown=10001:10001 /out/otelcol /otelcol
USER 10001:10001
EXPOSE 4317 4318 13133 8888
ENTRYPOINT ["/otelcol"]
CMD ["--config=/etc/otelcol-contrib/config.yaml"]
