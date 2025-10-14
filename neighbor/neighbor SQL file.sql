
-- Neighbor Marketplace Funnel — SQL Companion
-- Author: Paul Brown
-- Date: 2025-10-14
--
-- Purpose
--   Replicate the core steps from the Python notebook using SQL only,
--   so the analysis can run end‑to‑end in a warehouse (Snowflake/BigQuery/Postgres).
--
-- Assumptions
--   • Tables provided by the take‑home:
--       - all_search_events            
--       - view_listing_detail_events   
--       - reservations                 
--       - amplitude_user_ids           
--
-- How to use
--   1) Replace SCHEMA.TABLE names below if your tables live elsewhere.
--   2) Uncomment one SELECT at a time to materialize outputs, or wrap
--      the CTEs in CREATE TABLE / CREATE TEMP TABLE as desired.
--   3) Set the analysis window with the DATE parameters.
--
-- Outputs
--   A) funnel_user_summary       — per‑user flags & timestamps for Search → View → Book → Paid
--   B) funnel_overall            — counts & conversion rates across the window
--   C) funnel_by_week            — weekly counts/CR to visualize trends
--   D) view_to_book_latency      — distribution of time from first view → first book
--   E) host_portfolio_efficiency — bookings per 1,000 views by host portfolio size bucket
--
-- Notes
--   • This script should run with minimal edits on Snowflake/BigQuery/Postgres.
--   • If your event columns are named differently, search/replace the column names in the base CTEs.

-- Parameters
-- ==============================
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

-- ==============================
-- Host portfolio efficiency (bookings per 1,000 views)
-- Requires host_id on view events and listing_id on reservations.
-- ==============================
host_views AS (
  SELECT
    v.host_id,
    COUNT(*) AS views
  FROM view_events v
  WHERE v.host_id IS NOT NULL
  GROUP BY 1
),
host_bookings AS (
  SELECT
    COALESCE(v.host_id, NULL) AS host_id,
    COUNT(DISTINCT r.reservation_id) AS bookings
  FROM reservation_events r
  LEFT JOIN view_events v
    ON r.listing_id = v.listing_id             -- assumes listing_id is stable between tables
  WHERE COALESCE(v.host_id, NULL) IS NOT NULL
  GROUP BY 1
),
host_portfolio AS (
  SELECT
    host_id,
    COUNT(DISTINCT listing_id) AS listings
  FROM view_events
  WHERE host_id IS NOT NULL
  GROUP BY 1
),
host_portfolio_efficiency AS (
  SELECT
    hv.host_id,
    hp.listings,
    hv.views,
    COALESCE(hb.bookings,0) AS bookings,
    1000.0 * COALESCE(hb.bookings,0) / NULLIF(hv.views,0) AS bookings_per_1000_views,
    -- bucket by 10s: 1–10, 11–20, etc.
    CONCAT( ( ( (hp.listings - 1) / 10 ) * 10 + 1 ), '-', ( ( (hp.listings - 1) / 10 ) * 10 + 10 ) ) AS listing_bucket
  FROM host_views hv
  LEFT JOIN host_bookings hb USING (host_id)
  LEFT JOIN host_portfolio hp USING (host_id)
)

-- ==============================
-- SELECT the output you want to materialize:
-- ==============================

-- Overall funnel (counts & conversion rates)
-- SELECT * FROM funnel_overall;

-- Weekly trend
-- SELECT * FROM funnel_by_week;

-- Latency distribution stats
-- SELECT
--   COUNT(*) AS n,
--   PERCENTILE_CONT(hours_view_to_book, 0.50) OVER () AS p50_hours,
--   PERCENTILE_CONT(hours_view_to_book, 0.90) OVER () AS p90_hours
-- FROM view_to_book_latency;

-- Host portfolio efficiency (mean by bucket)
-- SELECT
--   listing_bucket,
--   AVG(bookings_per_1000_views) AS mean_bookings_per_1000_views,
--   COUNT(*) AS n_hosts
-- FROM host_portfolio_efficiency
-- GROUP BY 1
-- ORDER BY 1;


