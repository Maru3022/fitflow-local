FROM golang:1.27.3-alpine3.24 AS build

ARG JAEGER_SOURCE_COMMIT=d723f91447f29a345c288f37eb8d1ce7807bc0be

RUN apk add --no-cache git
RUN git init /src \
    && git -C /src remote add origin https://github.com/jaegertracing/jaeger.git \
    && git -C /src fetch --depth 1 origin "${JAEGER_SOURCE_COMMIT}" \
    && git -C /src checkout --detach FETCH_HEAD \
    && test "$(git -C /src rev-parse HEAD)" = "${JAEGER_SOURCE_COMMIT}"

WORKDIR /src
RUN go mod edit \
        -require=golang.org/x/net@v0.62.0 \
        -require=go.opentelemetry.io/collector/config/configgrpc@v1.71.0 \
        -require=go.opentelemetry.io/collector/config/confighttp@v1.71.0 \
    && go mod download \
        golang.org/x/net@v0.62.0 \
        go.opentelemetry.io/collector/config/configgrpc@v1.71.0 \
        go.opentelemetry.io/collector/config/confighttp@v1.71.0 \
    && go mod tidy

ENV CGO_ENABLED=0
RUN go build -trimpath -buildvcs=false -ldflags="-s -w" -o /jaeger-linux ./cmd/jaeger \
    && cp cmd/jaeger/sampling-strategies.json /sampling-strategies.json

FROM alpine:3.24.2

RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates \
    && addgroup -S -g 10001 jaeger \
    && adduser -S -D -H -u 10001 -G jaeger jaeger

ENV JAEGER_LISTEN_HOST=0.0.0.0

WORKDIR /cmd/jaeger
COPY --from=build --chown=10001:10001 /jaeger-linux ./jaeger-linux
COPY --from=build --chown=10001:10001 /sampling-strategies.json ./sampling-strategies.json

EXPOSE 4317 4318 16686 13133
VOLUME ["/tmp"]
USER 10001:10001
ENTRYPOINT ["/cmd/jaeger/jaeger-linux"]
