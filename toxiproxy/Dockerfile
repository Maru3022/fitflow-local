FROM golang:1.27.5-alpine3.24@sha256:f1ef89abc78421e7cf93adc301a92692c46fa5e082b4fdc5b6ca3088661ead33 AS builder

ARG TOXIPROXY_SOURCE_COMMIT=ff428b0e2c46af894c55711c2a3e427fce6b1ef2

RUN apk add --no-cache git
RUN git init /src \
    && git -C /src remote add origin https://github.com/Shopify/toxiproxy.git \
    && git -C /src fetch --depth 1 origin "$TOXIPROXY_SOURCE_COMMIT" \
    && git -C /src checkout --detach FETCH_HEAD

WORKDIR /src
RUN go mod edit -require=golang.org/x/net@v0.64.0 \
    && go mod download golang.org/x/net@v0.64.0 \
    && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/toxiproxy ./cmd/server \
    && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/toxiproxy-cli ./cmd/cli

FROM scratch

EXPOSE 8474
USER 65532:65532

ENTRYPOINT ["/toxiproxy"]
CMD ["-host=0.0.0.0"]

ENV LOG_LEVEL=info

COPY --from=builder /out/toxiproxy /toxiproxy
COPY --from=builder /out/toxiproxy-cli /toxiproxy-cli
