-- ============================================================
-- FitFlow ClickHouse Analytics Schema
-- ============================================================
-- Run: clickhouse-client --database fitflow --multiquery -f clickhouse/schema.sql
-- ============================================================

-- Database
CREATE DATABASE IF NOT EXISTS fitflow;
USE fitflow;

-- -----------------------------------------------------------
-- 1. training_events  (raw event stream from Kafka)
-- -----------------------------------------------------------
CREATE TABLE IF NOT EXISTS training_events
(
    event_id      UInt64,
    event_ts      DateTime64(3, 'UTC'),
    user_id       UInt64,
    session_id    String,
    event_type    LowCardinality(String),       -- workout_start / workout_end / exercise_done / rep_done / rest_end
    workout_id    UInt64,
    exercise_name String,
    duration_ms   UInt32,
    calories      Float64,
    sets          UInt8,
    reps          UInt8,
    weight_kg     Float64,
    rpe           UInt8,
    device        LowCardinality(String),        -- web / ios / android
    metadata      Map(LowCardinality(String), String),
    ip_country    LowCardinality(String) DEFAULT ''
)
ENGINE = MergeTree()
PARTITION BY toYYYYMM(event_ts)
ORDER BY (user_id, event_ts)
TTL event_ts + INTERVAL 90 DAY
SETTINGS index_granularity = 8192;

-- Materialized view: raw → daily_stats (push-down aggregate)
CREATE MATERIALIZED VIEW IF NOT EXISTS training_events_mv
ENGINE = MergeTree()
PARTITION BY toYYYYMM(event_date)
ORDER BY (event_date, event_type)
AS SELECT
    toDateTime(event_ts, 'UTC')                        AS event_ts,
    toDate(event_ts)                                  AS event_date,
    user_id,
    event_type,
    workout_id,
    duration_ms,
    calories,
    device,
    ip_country
FROM training_events;

-- -----------------------------------------------------------
-- 2. user_activity  (daily per-user rollup)
-- -----------------------------------------------------------
CREATE TABLE IF NOT EXISTS user_activity
(
    activity_date   Date,
    user_id         UInt64,
    total_events    UInt64,
    workout_count   UInt64,
    total_duration_s  Float64,
    total_calories  Float64,
    avg_rpe         Float64,
    unique_exercises UInt64,
    first_event_ts  DateTime64(3, 'UTC'),
    last_event_ts   DateTime64(3, 'UTC')
)
ENGINE = AggregatingMergeTree()
PARTITION BY toYYYYMM(activity_date)
ORDER BY (activity_date, user_id)
SETTINGS index_granularity = 8192;

-- Re-aggregate view from training_events_mv
CREATE MATERIALIZED VIEW IF NOT EXISTS user_activity_mv
ENGINE = SummingMergeTree()
PARTITION BY toYYYYMM(activity_date)
ORDER BY (activity_date, user_id)
AS SELECT
    toDate(event_ts)                    AS activity_date,
    user_id,
    count()                             AS total_events,
    sumIf(1, event_type = 'workout_end') AS workout_count,
    sum(duration_ms) / 1000.0           AS total_duration_s,
    sum(calories)                       AS total_calories,
    avgIf(toFloat64(0), false)          AS avg_rpe,   -- placeholder; real RPE lives in raw
    0                                   AS unique_exercises,
    min(event_ts)                       AS first_event_ts,
    max(event_ts)                       AS last_event_ts
FROM training_events_mv
GROUP BY activity_date, user_id;

-- -----------------------------------------------------------
-- 3. daily_stats  (global daily aggregates)
-- -----------------------------------------------------------
CREATE TABLE IF NOT EXISTS daily_stats
(
    stat_date          Date,
    active_users       UInt64,
    total_workouts     UInt64,
    total_events       UInt64,
    total_duration_s   Float64,
    total_calories     Float64,
    avg_duration_s     Float64,
    avg_calories       Float64,
    top_exercise       LowCardinality(String) DEFAULT '',
    top_device         LowCardinality(String) DEFAULT ''
)
ENGINE = MergeTree()
PARTITION BY toYYYYMM(stat_date)
ORDER BY stat_date
TTL stat_date + INTERVAL 365 DAY
SETTINGS index_granularity = 8192;

-- Materialized view for daily_stats
CREATE MATERIALIZED VIEW IF NOT EXISTS daily_stats_mv
ENGINE = MergeTree()
PARTITION BY toYYYYMM(stat_date)
ORDER BY stat_date
AS SELECT
    toDate(event_ts)                AS stat_date,
    uniq(user_id)                   AS active_users,
    sum(workout_count)              AS total_workouts,
    sum(total_events)               AS total_events,
    sum(total_duration_s)           AS total_duration_s,
    sum(total_calories)             AS total_calories,
    if(total_duration_s > 0, total_duration_s / total_workouts, 0) AS avg_duration_s,
    if(total_workouts > 0, total_calories / total_workouts, 0)    AS avg_calories,
    ''                              AS top_exercise,
    ''                              AS top_device
FROM user_activity_mv
GROUP BY stat_date;

-- -----------------------------------------------------------
-- 4. Kafka integration table (direct Kafka ingestion)
-- -----------------------------------------------------------
CREATE TABLE IF NOT EXISTS training_events_kafka
(
    event_id      UInt64,
    event_ts      DateTime64(3, 'UTC'),
    user_id       UInt64,
    session_id    String,
    event_type    LowCardinality(String),
    workout_id    UInt64,
    exercise_name String,
    duration_ms   UInt32,
    calories      Float64,
    sets          UInt8,
    reps          UInt8,
    weight_kg     Float64,
    rpe           UInt8,
    device        LowCardinality(String),
    metadata      Map(LowCardinality(String), String),
    ip_country    LowCardinality(String) DEFAULT ''
)
ENGINE = Kafka()
SETTINGS
    kafka_broker_list = 'kafka:9092',
    kafka_topic_list = 'training-events',
    kafka_format = 'JSONEachRow',
    kafka_num_consumers = 2;

-- Stream: Kafka table → raw table
CREATE MATERIZED VIEW IF NOT EXISTS training_events_kafka_mv
ENGINE = MergeTree()
PARTITION BY toYYYYMM(event_ts)
ORDER BY (user_id, event_ts)
AS SELECT *
FROM training_events_kafka;
