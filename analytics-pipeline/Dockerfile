FROM python:3.12.16-alpine3.25 AS builder

ENV PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_NO_CACHE_DIR=1

RUN apk upgrade --no-cache \
    && apk add --no-cache build-base linux-headers lz4-dev zstd-dev

WORKDIR /build
COPY requirements.txt .
RUN pip install --prefix=/install --no-cache-dir --requirement requirements.txt

FROM python:3.12.16-alpine3.25

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

RUN apk upgrade --no-cache \
    && apk add --no-cache ca-certificates lz4-libs zstd-libs \
    && addgroup -S -g 10001 fitflow \
    && adduser -S -D -H -u 10001 -G fitflow fitflow

WORKDIR /app

COPY --from=builder /install/ /usr/local/
COPY --chown=10001:10001 pipeline.py .

USER 10001:10001

ENTRYPOINT ["python", "pipeline.py"]
