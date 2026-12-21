-- Step 0: cleaned transactions joined to stores (master base view)
CREATE OR REPLACE VIEW database.schema.v_freshmart_clean AS
SELECT
  t.transaction_id,
  t.store_id,
  s.store_name,
  s.province,
  s.store_format,
  s.has_nearby_competitor,
  s.competitor_open_date,
  TO_DATE(t.transaction_date) AS transaction_date,
  DATE_FORMAT(TO_DATE(t.transaction_date), 'yyyy-MM') AS month,
  CASE WHEN MONTH(TO_DATE(t.transaction_date)) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  t.day_of_week,
  t.is_loyalty_member,
  t.payment_method,
  t.num_items,
  t.basket_value_zar,
  ROUND(t.basket_value_zar / NULLIF(t.num_items, 0), 2) AS zar_per_item,
  CASE
    WHEN t.num_items <= 10 THEN 'Small (1-10 items)'
    WHEN t.num_items <= 25 THEN 'Medium (11-25 items)'
    ELSE 'Large (26+ items)'
  END AS basket_size_group
FROM database.schema.freshmart_transactions t
LEFT JOIN database.schema.freshmart_stores s
  ON t.store_id = s.store_id;

SELECT COUNT(*) AS total_transactions FROM database.schema.v_freshmart_clean;

-- Step 1: monthly trend in transactions, average basket value, total revenue
CREATE OR REPLACE VIEW database.schema.v_freshmart_monthly_trend AS
SELECT
  month,
  CASE WHEN month <= '2025-06' THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(num_items), 2) AS avg_num_items,
  ROUND(SUM(basket_value_zar), 2) AS total_revenue_zar
FROM database.schema.v_freshmart_clean
GROUP BY month
ORDER BY month;

SELECT * FROM database.schema.v_freshmart_monthly_trend;

-- Step 2: first half vs second half of the year
CREATE OR REPLACE VIEW database.schema.v_freshmart_half_year_compare AS
SELECT
  half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(num_items), 2) AS avg_num_items,
  ROUND(SUM(basket_value_zar), 2) AS total_revenue_zar
FROM database.schema.v_freshmart_clean
GROUP BY half_year
ORDER BY half_year;

SELECT * FROM database.schema.v_freshmart_half_year_compare;

-- Step 3: loyalty split by month
CREATE OR REPLACE VIEW database.schema.v_freshmart_loyalty_monthly AS
SELECT
  month,
  CASE WHEN month <= '2025-06' THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  is_loyalty_member,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(num_items), 2) AS avg_num_items
FROM database.schema.v_freshmart_clean
GROUP BY month, is_loyalty_member
ORDER BY month, is_loyalty_member;

SELECT * FROM database.schema.v_freshmart_loyalty_monthly;

-- Step 4: loyalty split by half-year
CREATE OR REPLACE VIEW database.schema.v_freshmart_loyalty_half_year AS
SELECT
  half_year,
  is_loyalty_member,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(num_items), 2) AS avg_num_items
FROM database.schema.v_freshmart_clean
GROUP BY half_year, is_loyalty_member
ORDER BY half_year, is_loyalty_member;

SELECT * FROM database.schema.v_freshmart_loyalty_half_year;

-- Step 5: basket mix by month (share of Small / Medium / Large trips)
CREATE OR REPLACE VIEW database.schema.v_freshmart_basket_mix_monthly AS
SELECT
  month,
  CASE WHEN month <= '2025-06' THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  basket_size_group,
  COUNT(*) AS transactions,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY month), 1) AS share_of_trips_pct,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar
FROM database.schema.v_freshmart_clean
GROUP BY month, basket_size_group
ORDER BY month, basket_size_group;

SELECT * FROM database.schema.v_freshmart_basket_mix_monthly;

-- Step 6: basket mix by half-year
CREATE OR REPLACE VIEW database.schema.v_freshmart_basket_mix_half_year AS
SELECT
  half_year,
  basket_size_group,
  COUNT(*) AS transactions,
  ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (PARTITION BY half_year), 1) AS share_of_trips_pct
FROM database.schema.v_freshmart_clean
GROUP BY half_year, basket_size_group
ORDER BY half_year, basket_size_group;

SELECT * FROM database.schema.v_freshmart_basket_mix_half_year;

-- Step 7: competitor effect, before vs after competitor opened
CREATE OR REPLACE VIEW database.schema.v_freshmart_competitor_effect AS
SELECT
  CASE
    WHEN s.has_nearby_competitor = 'Yes'
     AND TO_DATE(t.transaction_date) >= TO_DATE(s.competitor_open_date)
    THEN 'After competitor opened'
    WHEN s.has_nearby_competitor = 'Yes'
    THEN 'Before competitor opened'
    ELSE 'No nearby competitor'
  END AS competitor_period,
  COUNT(*) AS transactions,
  ROUND(AVG(t.basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(t.num_items), 2) AS avg_num_items
FROM database.schema.freshmart_transactions t
LEFT JOIN database.schema.freshmart_stores s
  ON t.store_id = s.store_id
GROUP BY 1
ORDER BY 1;

SELECT * FROM database.schema.v_freshmart_competitor_effect;

-- Step 8: same stores, H1 vs H2, split by “ever had a competitor?”
CREATE OR REPLACE VIEW database.schema.v_freshmart_competitor_half_year AS
SELECT
  s.has_nearby_competitor,
  CASE WHEN MONTH(TO_DATE(t.transaction_date)) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(t.basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(t.num_items), 2) AS avg_num_items
FROM database.schema.freshmart_transactions t
LEFT JOIN database.schema.freshmart_stores s
  ON t.store_id = s.store_id
GROUP BY s.has_nearby_competitor, 2
ORDER BY s.has_nearby_competitor, 2;

SELECT * FROM database.schema.v_freshmart_competitor_half_year;

-- Step 9: store format and province comparison
CREATE OR REPLACE VIEW database.schema.v_freshmart_format_province AS
SELECT
  s.store_format,
  s.province,
  CASE WHEN MONTH(TO_DATE(t.transaction_date)) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(t.basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(t.num_items), 2) AS avg_num_items
FROM database.schema.freshmart_transactions t
LEFT JOIN database.schema.freshmart_stores s
  ON t.store_id = s.store_id
GROUP BY s.store_format, s.province, 3
ORDER BY s.store_format, s.province, 3;

SELECT * FROM database.schema.v_freshmart_format_province;

-- Step 10: stockout days vs normal days
CREATE OR REPLACE VIEW database.schema.v_freshmart_stockout_daily AS
SELECT
  TO_DATE(t.transaction_date) AS transaction_date,
  t.store_id,
  COUNT(*) AS transactions,
  ROUND(AVG(t.basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(t.num_items), 2) AS avg_num_items,
  MAX(CASE WHEN so.stockout_id IS NOT NULL THEN 'Yes' ELSE 'No' END) AS had_stockout_that_day
FROM database.schema.freshmart_transactions t
LEFT JOIN database.schema.freshmart_stockouts so
  ON t.store_id = so.store_id
 AND TO_DATE(t.transaction_date) = TO_DATE(so.date)
GROUP BY TO_DATE(t.transaction_date), t.store_id;

CREATE OR REPLACE VIEW database.schema.v_freshmart_stockout_compare AS
SELECT
  CASE WHEN MONTH(transaction_date) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
  had_stockout_that_day,
  COUNT(*) AS store_days,
  SUM(transactions) AS transactions,
  ROUND(AVG(avg_basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(avg_num_items), 2) AS avg_num_items
FROM database.schema.v_freshmart_stockout_daily
WHERE transaction_date >= '2025-09-01'
GROUP BY 1, 2;

SELECT * FROM database.schema.v_freshmart_stockout_compare;

-- Step 11: payment method and day of week
CREATE OR REPLACE VIEW database.schema.v_freshmart_payment_day AS
SELECT
  payment_method,
  half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
  ROUND(AVG(num_items), 2) AS avg_num_items
FROM database.schema.v_freshmart_clean
GROUP BY payment_method, half_year
ORDER BY payment_method, half_year;

SELECT * FROM database.schema.v_freshmart_payment_day;

CREATE OR REPLACE VIEW database.schema.v_freshmart_day_of_week_trend AS
SELECT
  day_of_week,
  half_year,
  COUNT(*) AS transactions,
  ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar
FROM database.schema.v_freshmart_clean
GROUP BY day_of_week, half_year
ORDER BY half_year, day_of_week;

SELECT * FROM database.schema.v_freshmart_day_of_week_trend;

-- Step 12: store scorecard, H1 vs H2
CREATE OR REPLACE VIEW database.schema.v_freshmart_store_scorecard AS
SELECT
  store_id,
  store_name,
  province,
  store_format,
  has_nearby_competitor,
  ROUND(AVG(CASE WHEN half_year = 'H1 (Jan-Jun)' THEN basket_value_zar END), 2) AS avg_basket_h1,
  ROUND(AVG(CASE WHEN half_year = 'H2 (Jul-Dec)' THEN basket_value_zar END), 2) AS avg_basket_h2,
  ROUND(
    AVG(CASE WHEN half_year = 'H2 (Jul-Dec)' THEN basket_value_zar END)
    - AVG(CASE WHEN half_year = 'H1 (Jan-Jun)' THEN basket_value_zar END), 2
  ) AS change_in_avg_basket_zar,
  ROUND(
    (AVG(CASE WHEN half_year = 'H2 (Jul-Dec)' THEN basket_value_zar END)
    - AVG(CASE WHEN half_year = 'H1 (Jan-Jun)' THEN basket_value_zar END))
    / NULLIF(AVG(CASE WHEN half_year = 'H1 (Jan-Jun)' THEN basket_value_zar END), 0) * 100, 1
  ) AS change_pct
FROM database.schema.v_freshmart_clean
GROUP BY store_id, store_name, province, store_format, has_nearby_competitor
ORDER BY change_in_avg_basket_zar ASC;

SELECT * FROM database.schema.v_freshmart_store_scorecard;

-- =============================================================
-- Step 13: MASTER DASHBOARD VIEW — one result with ALL analyses
-- =============================================================
CREATE OR REPLACE VIEW database.schema.v_freshmart_master_dashboard AS
WITH store_totals AS (
  SELECT store_id, store_name, COUNT(*) AS all_transactions
  FROM database.schema.v_freshmart_clean
  GROUP BY store_id, store_name
),
keep_store AS (
  SELECT store_id, store_name
  FROM (
    SELECT store_id, store_name,
           ROW_NUMBER() OVER (PARTITION BY store_name ORDER BY all_transactions DESC, store_id ASC) AS rn
    FROM store_totals
  )
  WHERE rn = 1
),
store_period AS (
  SELECT
    store_id,
    store_name,
    province,
    store_format,
    has_nearby_competitor,
    competitor_open_date,
    half_year,
    COUNT(*) AS transactions,
    ROUND(SUM(basket_value_zar), 2) AS total_revenue_zar,
    ROUND(AVG(basket_value_zar), 2) AS avg_basket_value_zar,
    ROUND(AVG(num_items), 2) AS avg_num_items,
    ROUND(AVG(zar_per_item), 2) AS avg_zar_per_item,
    ROUND(COUNT(CASE WHEN is_loyalty_member = 'Yes' THEN 1 END) * 100.0 / COUNT(*), 1) AS loyalty_share_pct,
    ROUND(AVG(CASE WHEN is_loyalty_member = 'Yes' THEN basket_value_zar END), 2) AS avg_basket_loyalty,
    ROUND(AVG(CASE WHEN is_loyalty_member = 'No' THEN basket_value_zar END), 2) AS avg_basket_non_loyalty,
    ROUND(COUNT(CASE WHEN basket_size_group = 'Small (1-10 items)' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_small_pct,
    ROUND(COUNT(CASE WHEN basket_size_group = 'Medium (11-25 items)' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_medium_pct,
    ROUND(COUNT(CASE WHEN basket_size_group = 'Large (26+ items)' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_large_pct,
    ROUND(AVG(CASE WHEN basket_size_group = 'Small (1-10 items)' THEN basket_value_zar END), 2) AS avg_basket_small,
    ROUND(AVG(CASE WHEN basket_size_group = 'Medium (11-25 items)' THEN basket_value_zar END), 2) AS avg_basket_medium,
    ROUND(AVG(CASE WHEN basket_size_group = 'Large (26+ items)' THEN basket_value_zar END), 2) AS avg_basket_large,
    COUNT(CASE WHEN payment_method = 'Cash' THEN 1 END) AS trans_cash,
    COUNT(CASE WHEN payment_method = 'Card' THEN 1 END) AS trans_card,
    COUNT(CASE WHEN payment_method = 'Mobile' THEN 1 END) AS trans_mobile,
    ROUND(COUNT(CASE WHEN payment_method = 'Card' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_card_pct,
    ROUND(COUNT(CASE WHEN payment_method = 'Cash' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_cash_pct,
    ROUND(COUNT(CASE WHEN payment_method = 'Mobile' THEN 1 END) * 100.0 / COUNT(*), 1) AS share_mobile_pct,
    COUNT(CASE WHEN day_of_week IN ('Saturday', 'Sunday') THEN 1 END) AS weekend_transactions,
    COUNT(CASE WHEN day_of_week NOT IN ('Saturday', 'Sunday') THEN 1 END) AS weekday_transactions,
    ROUND(AVG(CASE WHEN day_of_week IN ('Saturday', 'Sunday') THEN basket_value_zar END), 2) AS avg_basket_weekend,
    ROUND(AVG(CASE WHEN day_of_week NOT IN ('Saturday', 'Sunday') THEN basket_value_zar END), 2) AS avg_basket_weekday
  FROM database.schema.v_freshmart_clean
  WHERE store_id IN (SELECT store_id FROM keep_store)
  GROUP BY store_id, store_name, province, store_format, has_nearby_competitor, competitor_open_date, half_year
),
stockout_agg AS (
  SELECT
    store_id,
    CASE WHEN MONTH(transaction_date) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END AS half_year,
    SUM(CASE WHEN had_stockout_that_day = 'Yes' THEN 1 ELSE 0 END) AS store_days_with_stockout,
    SUM(CASE WHEN had_stockout_that_day = 'No' THEN 1 ELSE 0 END) AS store_days_no_stockout,
    ROUND(AVG(CASE WHEN had_stockout_that_day = 'Yes' THEN avg_basket_value_zar END), 2) AS avg_basket_stockout_days,
    ROUND(AVG(CASE WHEN had_stockout_that_day = 'No' THEN avg_basket_value_zar END), 2) AS avg_basket_normal_days
  FROM database.schema.v_freshmart_stockout_daily
  GROUP BY store_id, CASE WHEN MONTH(transaction_date) <= 6 THEN 'H1 (Jan-Jun)' ELSE 'H2 (Jul-Dec)' END
)
SELECT
  sp.*,
  CASE
    WHEN sp.has_nearby_competitor = 'No' THEN 'No nearby competitor'
    WHEN TO_DATE(sp.competitor_open_date) <= CASE WHEN sp.half_year = 'H1 (Jan-Jun)' THEN DATE'2025-01-01' ELSE DATE'2025-07-01' END THEN 'After competitor opened'
    WHEN TO_DATE(sp.competitor_open_date) <= CASE WHEN sp.half_year = 'H1 (Jan-Jun)' THEN DATE'2025-06-30' ELSE DATE'2025-12-31' END THEN 'Competitor opened during this half'
    ELSE 'Before competitor opened'
  END AS competitor_period,
  COALESCE(sa.store_days_with_stockout, 0) AS store_days_with_stockout,
  COALESCE(sa.store_days_no_stockout, 0) AS store_days_no_stockout,
  sa.avg_basket_stockout_days,
  sa.avg_basket_normal_days
FROM store_period sp
LEFT JOIN stockout_agg sa
  ON sp.store_id = sa.store_id AND sp.half_year = sa.half_year;

-- FINAL RESULT: everything in one table for your Excel dashboard
SELECT * FROM database.schema.v_freshmart_master_dashboard
ORDER BY store_name, half_year;
