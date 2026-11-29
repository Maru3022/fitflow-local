FROM golang:1.27.3-alpine@sha256:fa3d596898d9f126af7c01d14ee7597bab3f39cccf392ef36b69fe77cd681f18 AS builder

ARG TOXIPROXY_SOURCE_COMMIT=ff428b0e2c46af894c55711c2a3e427fce6b1ef2

RUN apk add --no-cache git
RUN git init /src \
    && git -C /src remote add origin https://github.com/Shopify/toxiproxy.git \
    && git -C /src fetch --depth 1 origin "$TOXIPROXY_SOURCE_COMMIT" \
    && git -C /src checkout --detach FETCH_HEAD

WORKDIR /src
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/toxiproxy ./cmd/server \
    && CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/toxiproxy-cli ./cmd/cli

FROM scratch

EXPOSE 8474
ENTRYPOINT ["/toxiproxy"]
CMD ["-host=0.0.0.0"]

ENV LOG_LEVEL=info

COPY --from=builder /out/toxiproxy /toxiproxy
COPY --from=builder /out/toxiproxy-cli /toxiproxy-cli
