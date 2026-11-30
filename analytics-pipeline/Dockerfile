FROM python:3.12-slim

WORKDIR /app

RUN pip install --no-cache-dir \
    clickhouse-connect \
    kafka-python-ng

COPY pipeline.py .

ENTRYPOINT ["python", "pipeline.py"]
