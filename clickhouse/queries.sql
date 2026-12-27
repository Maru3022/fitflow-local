-- ============================================================
-- FitFlow ClickHouse Analytics — Example Queries
-- ============================================================
-- Run: clickhouse-client --database fitflow
-- ============================================================

-- -----------------------------------------------------------
-- Q1. Daily active users (last 30 days)
-- -----------------------------------------------------------
SELECT
    stat_date,
    active_users,
    total_workouts,
    round(avg_duration_s / 60, 1) AS avg_workout_min
FROM daily_stats
WHERE stat_date >= today() - INTERVAL 30 DAY
ORDER BY stat_date DESC
LIMIT 30;

-- -----------------------------------------------------------
-- Q2. Top exercises by total reps (all time)
-- -----------------------------------------------------------
SELECT
    exercise_name,
    count()                         AS times_done,
    sum(reps)                       AS total_reps,
    round(avg(weight_kg), 1)        AS avg_weight_kg,
    round(avg(rpe), 1)              AS avg_rpe
FROM training_events
WHERE event_type = 'exercise_done'
  AND exercise_name != ''
GROUP BY exercise_name
ORDER BY total_reps DESC
LIMIT 10;

-- -----------------------------------------------------------
-- Q3. User retention cohort (day-7 return rate)
-- -----------------------------------------------------------
WITH first_active AS (
    SELECT
        user_id,
        toMonday(toDate(first_event_ts)) AS cohort_monday
    FROM user_activity_mv
    GROUP BY user_id, cohort_monday
    HAVING first_event_ts = min(first_event_ts)
)
SELECT
    cohort_monday,
    count() AS cohort_size,
    countIf(
        (SELECT count() FROM user_activity_mv
         WHERE user_id = fa.user_id
           AND activity_date BETWEEN fa.cohort_monday + INTERVAL 7 DAY
                                 AND fa.cohort_monday + INTERVAL 13 DAY) > 0
    ) AS returned_day7,
    round(100.0 * returned_day7 / cohort_size, 1) AS return_rate_pct
FROM first_active fa
GROUP BY cohort_monday
ORDER BY cohort_monday DESC
LIMIT 12;

-- -----------------------------------------------------------
-- Q4. Workout duration distribution (histogram buckets)
-- -----------------------------------------------------------
SELECT
    bucket,
    count() AS workout_count,
    round(100.0 * count() / sumCount(), 1) AS pct
FROM (
    SELECT
        CASE
            WHEN total_duration_s < 300  THEN '< 5 min'
            WHEN total_duration_s < 600  THEN '5-10 min'
            WHEN total_duration_s < 1200 THEN '10-20 min'
            WHEN total_duration_s < 1800 THEN '20-30 min'
            WHEN total_duration_s < 3600 THEN '30-60 min'
            ELSE '> 60 min'
        END AS bucket
    FROM user_activity_mv
    WHERE workout_count > 0
)
GROUP BY bucket
ORDER BY FIELD(bucket, '< 5 min', '5-10 min', '10-20 min', '20-30 min', '30-60 min', '> 60 min');

-- -----------------------------------------------------------
-- Q5. Device breakdown & engagement
-- -----------------------------------------------------------
SELECT
    device,
    uniq(user_id)        AS users,
    sum(workout_count)   AS workouts,
    round(sum(total_duration_s) / 60, 0) AS total_workout_min,
    round(sum(total_calories), 0)        AS total_calories
FROM user_activity_mv
GROUP BY device
ORDER BY users DESC;

-- -----------------------------------------------------------
-- Q6. Real-time: events in the last 5 minutes
-- -----------------------------------------------------------
SELECT
    event_type,
    count() AS event_count,
    uniq(user_id) AS active_users
FROM training_events
WHERE event_ts >= now() - INTERVAL 5 MINUTE
GROUP BY event_type
ORDER BY event_count DESC;

-- -----------------------------------------------------------
-- Q7. Top 20 users by weekly workout volume
-- -----------------------------------------------------------
SELECT
    user_id,
    count() AS workouts_this_week,
    round(sum(total_duration_s) / 60, 1) AS total_min,
    round(sum(total_calories), 0) AS total_cal
FROM user_activity_mv
WHERE activity_date >= today() - INTERVAL 7 DAY
GROUP BY user_id
ORDER BY workouts_this_week DESC
LIMIT 20;

-- -----------------------------------------------------------
-- Q8. Calories burn leaderboard (all time, top 10)
-- -----------------------------------------------------------
SELECT
    ua.user_id,
    u.username,
    round(sum(ua.total_calories), 0) AS total_calories,
    sum(ua.workout_count)            AS total_workouts,
    round(sum(ua.total_duration_s) / 3600, 1) AS total_hours
FROM user_activity_mv ua
-- Assumes a ClickHouse table or external data source for user names
LEFT JOIN (SELECT user_id, username FROM system.users) u ON ua.user_id = u.user_id
GROUP BY ua.user_id, u.username
ORDER BY total_calories DESC
LIMIT 10;

-- -----------------------------------------------------------
-- Q9. Workout completion rate (started vs ended)
-- -----------------------------------------------------------
SELECT
    countIf(event_type = 'workout_start')  AS started,
    countIf(event_type = 'workout_end')    AS completed,
    round(100.0 * completed / NULLIF(started, 0), 1) AS completion_pct
FROM training_events;

-- -----------------------------------------------------------
-- Q10. Country-level engagement (requires ip_country)
-- -----------------------------------------------------------
SELECT
    ip_country,
    uniq(user_id) AS users,
    sum(workout_count) AS workouts,
    round(sum(total_calories), 0) AS total_calories
FROM user_activity_mv
GROUP BY ip_country
HAVING users >= 5
ORDER BY users DESC
LIMIT 15;
