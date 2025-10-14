-- Neighbor Marketplace Funnel — SQL Companion
-- Author: Paul Brown
-- Date: 2025-10-14
--
-- Purpose
--   End-to-end funnel analysis using SQL to measure user flow through
--   Search → View → Book → Paid stages and calculate conversion rates,
--   weekly trends, and time-to-conversion metrics by first channel.
--
-- Source Tables
--   • all_search_events
--   • view_listing_detail_events
--   • reservations
--   • amplitude_user_ids
--
-- Usage
--   1) Update schema/table references as needed.
--   2) Set analysis dates in the params CTE.
--   3) Uncomment a final SELECT to view results:
--        • funnel_user_summary          – per-user funnel timestamps & flags
--        • funnel_overall               – overall conversion metrics
--        • funnel_by_week               – weekly conversion trends
--        • funnel_by_channel            – conversion by first attribution channel
--        • search_to_paid_latency       – median and p90 hours from search → paid
--
-- Notes
--   • Works on Snowflake, BigQuery, or Postgres with minimal syntax changes.
--   • Replace column names in base CTEs if your dataset differs.

-- Parameters
-- Set your analysis window here

WITH
params AS (
  SELECT
    DATE '2023-01-01' AS start_date,
    DATE '2023-12-31' AS end_date,
    30 AS window_days -- conversion window after a search
),

-- Get IDs
id_map AS (
  SELECT DISTINCT
    amplitude_id,
    user_id
  FROM amplitude_user_ids
),

-- Base events (trim to window, noticed very few records into 2024)
search_events AS (
  SELECT
    COALESCE(e.user_id, m.user_id) AS user_id,
    e.amplitude_id,
    CAST(e.event_time AS TIMESTAMP) AS event_ts,
    CAST(e.event_date AS TIMESTAMP) AS event_date,
    e.event_uuid,
    e.search_id,
    e.prior_search_id,
    e.search_type,
    e.search_term
  FROM all_search_events e
  LEFT JOIN id_map m USING (amplitude_id)
  JOIN params p ON CAST(e.search_ts AS DATE) BETWEEN p.start_date AND p.end_date
),
view_events AS (
  SELECT
    COALESCE(e.user_id, m.user_id) AS user_id,
    e.amplitude_id,
    CAST(e.event_time AS TIMESTAMP) AS event_ts,
    CAST(e.event_date AS TIMESTAMP) AS event_date,
    e.event_uuid,
    e.event_type,
    e.listing_id,
    e.click_dma,
    e.first_attribution_source
  FROM view_listing_detail_events e
  LEFT JOIN id_map m USING (amplitude_id)
  JOIN params p ON CAST(e.view_ts AS DATE) BETWEEN p.start_date AND p.end_date
),
reservation_events AS (
  SELECT
    COALESCE(r.user_id, m.user_id) AS user_id,
    r.amplitude_id,
    CAST(r.created_at AS TIMESTAMP) AS created_at,
    CAST(r.approved_at AS TIMESTAMP) AS approved_at,
    CAST(r.successful_payment_collected_at AS TIMESTAMP) AS successful_payment_collected_at,
    r.reservation_id,
    r.host_user_id
    r.list_id,
    r.host_id,
    r.dma,
  FROM reservations r
  LEFT JOIN id_map m USING (amplitude_id)
  JOIN params p ON CAST(r.created_at AS DATE) BETWEEN p.start_date AND p.end_date
),

-- first touches per user
first_search AS (
  SELECT
    user_id,
    MIN(event_ts) AS first_search_ts
  FROM search_events
  WHERE user_id IS NOT NULL
  GROUP BY 1
),
first_view AS (
  SELECT
    user_id,
    MIN(event_ts) AS first_view_ts
  FROM view_events
  WHERE user_id IS NOT NULL
  GROUP BY 1
),
first_book AS (
  SELECT
    user_id,
    MIN(created_at) AS first_book_ts
  FROM reservation_events
  WHERE user_id IS NOT NULL
  GROUP BY 1
),
first_paid AS (
  SELECT DISTINCT
    user_id,
    successful_payment_collected_at AS first_paid_at
  FROM reservation_events
  WHERE user_id IS NOT NULL
  AND successful_payment_collected_at IS NOT NULL
),

-- user-level funnel anchored to first search
funnel_user_summary AS (
  SELECT
    s.user_id,
    s.first_search_ts,
    v.first_view_ts,
    b.first_book_ts,
    p.first_paid_at,
    CASE
      WHEN v.first_view_ts BETWEEN s.first_search_ts
                               AND s.first_search_ts + INTERVAL '1 day' * (SELECT window_days FROM params)
      THEN 1 ELSE 0 END AS viewed_after_search,
    CASE
      WHEN b.first_book_ts BETWEEN s.first_search_ts
                               AND s.first_search_ts + INTERVAL '1 day' * (SELECT window_days FROM params)
      THEN 1 ELSE 0 END AS booked_after_search,
    CASE
      WHEN p.first_paid_at BETWEEN s.first_search_ts
                               AND s.first_search_ts + INTERVAL '1 day' * (SELECT window_days FROM params)
      THEN 1 ELSE 0 END AS paid_after_search
  FROM first_search s
  LEFT JOIN first_view v USING (user_id)
  LEFT JOIN first_book b USING (user_id)
  LEFT JOIN first_paid p USING (user_id)
),

-- overall funnel metrics
funnel_overall AS (
  SELECT
    COUNT(*) AS users_searched,
    SUM(viewed_after_search) AS users_viewed,
    SUM(booked_after_search) AS users_booked,
    SUM(paid_after_search)   AS users_paid,
    1.0 * SUM(viewed_after_search) / NULLIF(COUNT(*), 0) AS cr_search_to_view,
    1.0 * SUM(booked_after_search) / NULLIF(SUM(viewed_after_search), 0) AS cr_view_to_book,
    1.0 * SUM(paid_after_search)   / NULLIF(COUNT(*), 0) AS cr_search_to_paid
  FROM funnel_user_summary
),

-- weekly trend by first search
funnel_by_week AS (
  SELECT
    DATE_TRUNC('week', first_search_ts) AS week_start,
    COUNT(*) AS users_searched,
    SUM(viewed_after_search) AS users_viewed,
    SUM(booked_after_search) AS users_booked,
    SUM(paid_after_search)   AS users_paid,
    1.0 * SUM(viewed_after_search) / NULLIF(COUNT(*), 0)                 AS cr_search_to_view,
    1.0 * SUM(booked_after_search) / NULLIF(SUM(viewed_after_search), 0) AS cr_view_to_book,
    1.0 * SUM(paid_after_search)   / NULLIF(COUNT(*), 0)                 AS cr_search_to_paid
  FROM funnel_user_summary
  GROUP BY 1
  ORDER BY 1
),

-- time from first view to first book (hours)
view_to_book_latency AS (
  SELECT
    f.user_id,
    EXTRACT(EPOCH FROM (f.first_book_ts - f.first_view_ts)) / 3600.0 AS hours_view_to_book
  FROM funnel_user_summary f
  WHERE f.first_view_ts IS NOT NULL
    AND f.first_book_ts IS NOT NULL
    AND f.first_book_ts >= f.first_view_ts
),

-- derive each user's first channel (earliest attribution on views)
first_channel AS (
  SELECT user_id, first_attribution_source AS first_channel
  FROM (
    SELECT
      v.user_id,
      v.first_attribution_source,
      v.event_ts,
      ROW_NUMBER() OVER (PARTITION BY v.user_id ORDER BY v.event_ts) AS rn
    FROM view_events v
    WHERE v.user_id IS NOT NULL
      AND v.first_attribution_source IS NOT NULL
  ) t
  WHERE rn = 1
),

-- enrich funnel with channel + time from search to paid (hours)
funnel_user_summary_with_channel AS (
  SELECT
    f.*,
    fc.first_channel,
    CASE
      WHEN f.first_paid_at IS NOT NULL AND f.first_search_ts IS NOT NULL
      THEN EXTRACT(EPOCH FROM (f.first_paid_at - f.first_search_ts)) / 3600.0
      ELSE NULL
    END AS hours_search_to_paid
  FROM funnel_user_summary f
  LEFT JOIN first_channel fc
    USING (user_id)
),

-- conversion by first channel
funnel_by_channel AS (
  SELECT
    COALESCE(first_channel, 'unknown') AS first_channel,
    COUNT(*) AS users_searched,
    SUM(viewed_after_search) AS users_viewed,
    SUM(booked_after_search) AS users_booked,
    SUM(paid_after_search) AS users_paid,
    1.0 * SUM(viewed_after_search) / NULLIF(COUNT(*), 0) AS cr_search_to_view,
    1.0 * SUM(booked_after_search) / NULLIF(SUM(viewed_after_search), 0) AS cr_view_to_book,
    1.0 * SUM(paid_after_search)   / NULLIF(COUNT(*), 0) AS cr_search_to_paid,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY hours_search_to_paid) AS p50_hours_search_to_paid,
    PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY hours_search_to_paid) AS p90_hours_search_to_paid
  FROM funnel_user_summary_with_channel
  GROUP BY 1
  ORDER BY 1
),

-- overall latency (no channel), looking for median and percentiles
search_to_paid_latency AS (
  SELECT
    COUNT(*) AS n_users_with_paid,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY hours_search_to_paid) AS p50_hours_search_to_paid,
    PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY hours_search_to_paid) AS p90_hours_search_to_paid
  FROM funnel_user_summary_with_channel
  WHERE hours_search_to_paid IS NOT NULL
)



