-- ============================================================
-- Deeper Analysis Exports (CSV outputs for slide charts/tables)
-- Run: psql -h localhost -p 5432 -U postgres postgres -f analysis.sql
-- Note: CSVs will be overwritten if they already exist.
--
-- Table assumption: retail
-- Columns: invoice_no, stock_code, description, quantity, unit_price, invoice_date, customer_id, country
--
-- Key definitions used:
-- - is_cancelled: invoice_no starts with 'C'
-- - valid_line_revenue: quantity > 0 AND unit_price > 0
-- - net revenue views: exclude cancelled invoices AND invalid lines
-- ============================================================

\pset footer off
\pset format csv

-- ============================================================
-- INSIGHT 1 (DEEP): Customer revenue distribution + top vs avg/median
-- ============================================================

-- I1-A. Customer net revenue distribution (use for histogram / log-scale)
\o customer_revenue_net.csv
COPY (
  WITH base AS (
    SELECT
      invoice_no,
      customer_id,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
    WHERE customer_id IS NOT NULL
  )
  SELECT
    customer_id,
    SUM(line_revenue_valid) AS customer_revenue
  FROM base
  WHERE is_cancelled = FALSE
    AND line_revenue_valid IS NOT NULL
  GROUP BY customer_id
  ORDER BY customer_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- I1-B. Customer revenue stats (mean/median/p90/p95/p99)
\o customer_revenue_stats.csv
COPY (
  WITH base AS (
    SELECT
      invoice_no,
      customer_id,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
    WHERE customer_id IS NOT NULL
  ),
  cust AS (
    SELECT
      customer_id,
      SUM(line_revenue_valid) AS customer_revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY customer_id
  )
  SELECT
    COUNT(*) AS n_customers,
    AVG(customer_revenue) AS avg_revenue,
    PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY customer_revenue) AS median_revenue,
    PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY customer_revenue) AS p90_revenue,
    PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY customer_revenue) AS p95_revenue,
    PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY customer_revenue) AS p99_revenue
  FROM cust
) TO STDOUT WITH CSV HEADER;
\o

-- I1-C. Top 50 customers (for “top vs average” slide callout table)
\o top_customers_net.csv
COPY (
  WITH base AS (
    SELECT
      customer_id,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
    WHERE customer_id IS NOT NULL
  ),
  cust AS (
    SELECT
      customer_id,
      SUM(line_revenue_valid) AS customer_revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY customer_id
  )
  SELECT customer_id, customer_revenue
  FROM cust
  ORDER BY customer_revenue DESC
  LIMIT 50
) TO STDOUT WITH CSV HEADER;
\o

-- ============================================================
-- INSIGHT 2 (DEEP): Seasonality (YoY) + Month stability (avg + std)
-- ============================================================

-- I2-A. Monthly revenue by year (YoY lines)
\o monthly_revenue_by_year.csv
COPY (
  WITH base AS (
    SELECT
      invoice_date::timestamp AS invoice_date,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  )
  SELECT
    EXTRACT(YEAR FROM invoice_date)::int AS year,
    EXTRACT(MONTH FROM invoice_date)::int AS month,
    TO_CHAR(DATE_TRUNC('month', invoice_date), 'YYYYMM') AS yyyymm,
    SUM(line_revenue_valid) AS revenue
  FROM base
  WHERE is_cancelled = FALSE
    AND line_revenue_valid IS NOT NULL
  GROUP BY 1,2,3
  ORDER BY 1,2
) TO STDOUT WITH CSV HEADER;
\o

-- I2-B. Month-of-year stability across years (avg + std dev)
\o month_of_year_stability.csv
COPY (
  WITH base AS (
    SELECT
      invoice_date::timestamp AS invoice_date,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  ),
  by_year AS (
    SELECT
      EXTRACT(YEAR FROM invoice_date)::int AS year,
      EXTRACT(MONTH FROM invoice_date)::int AS month,
      SUM(line_revenue_valid) AS revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY 1,2
  )
  SELECT
    month,
    AVG(revenue) AS avg_month_revenue,
    STDDEV_POP(revenue) AS std_month_revenue
  FROM by_year
  GROUP BY month
  ORDER BY month
) TO STDOUT WITH CSV HEADER;
\o

-- ============================================================
-- INSIGHT 3 (DEEP): SKU concentration (Pareto) + top SKU trends over time
-- ============================================================

-- I3-A. SKU net revenue (for ranking + labeling)
\o sku_revenue_net.csv
COPY (
  WITH base AS (
    SELECT
      stock_code,
      NULLIF(TRIM(description), '') AS description,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  )
  SELECT
    stock_code,
    COALESCE(MAX(description), stock_code) AS sku_name,
    SUM(line_revenue_valid) AS sku_revenue
  FROM base
  WHERE is_cancelled = FALSE
    AND line_revenue_valid IS NOT NULL
  GROUP BY stock_code
  ORDER BY sku_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- I3-B. SKU Pareto curve (SKU share vs cumulative revenue share)
\o sku_pareto_net.csv
COPY (
  WITH base AS (
    SELECT
      stock_code,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  ),
  sku_rev AS (
    SELECT
      stock_code,
      SUM(line_revenue_valid) AS sku_revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY stock_code
  ),
  ranked AS (
    SELECT
      stock_code,
      sku_revenue,
      ROW_NUMBER() OVER (ORDER BY sku_revenue DESC) AS rn,
      COUNT(*) OVER () AS total_skus,
      SUM(sku_revenue) OVER () AS total_revenue,
      SUM(sku_revenue) OVER (ORDER BY sku_revenue DESC) AS cum_revenue
    FROM sku_rev
  )
  SELECT
    rn,
    total_skus,
    stock_code,
    sku_revenue,
    (rn::numeric / total_skus) AS sku_share,
    (cum_revenue / total_revenue) AS cum_revenue_share
  FROM ranked
  ORDER BY rn
) TO STDOUT WITH CSV HEADER;
\o

-- I3-C. Monthly revenue for top 5 SKUs (trend / stability)
\o top5_skus_monthly_revenue.csv
COPY (
  WITH base AS (
    SELECT
      stock_code,
      invoice_date::timestamp AS invoice_date,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  ),
  sku_rev AS (
    SELECT
      stock_code,
      SUM(line_revenue_valid) AS sku_revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY stock_code
  ),
  top5 AS (
    SELECT stock_code
    FROM sku_rev
    ORDER BY sku_revenue DESC
    LIMIT 5
  )
  SELECT
    TO_CHAR(DATE_TRUNC('month', invoice_date), 'YYYYMM') AS yyyymm,
    stock_code,
    SUM(line_revenue_valid) AS revenue
  FROM base
  WHERE is_cancelled = FALSE
    AND line_revenue_valid IS NOT NULL
    AND stock_code IN (SELECT stock_code FROM top5)
  GROUP BY 1,2
  ORDER BY 1,2
) TO STDOUT WITH CSV HEADER;
\o

-- ============================================================
-- INSIGHT 4 (DEEP): Where + when top SKUs perform (geo emphasis)
-- ============================================================

-- I4-A. Country revenue split for top 5 SKUs (where they win)
\o top5_skus_country_revenue.csv
COPY (
  WITH base AS (
    SELECT
      stock_code,
      NULLIF(TRIM(country), '') AS country,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  ),
  sku_rev AS (
    SELECT
      stock_code,
      SUM(line_revenue_valid) AS sku_revenue
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
    GROUP BY stock_code
  ),
  top5 AS (
    SELECT stock_code
    FROM sku_rev
    ORDER BY sku_revenue DESC
    LIMIT 5
  )
  SELECT
    country,
    stock_code,
    SUM(line_revenue_valid) AS revenue
  FROM base
  WHERE is_cancelled = FALSE
    AND line_revenue_valid IS NOT NULL
    AND country IS NOT NULL
    AND stock_code IN (SELECT stock_code FROM top5)
  GROUP BY 1,2
  ORDER BY revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- ============================================================
-- INSIGHT 5 (DEEP): Geographic segmentation (Revenue vs AOV)
-- ============================================================

-- I5-A. Country metrics based on invoice-level AOV (net)
\o country_metrics_net.csv
COPY (
  WITH base AS (
    SELECT
      invoice_no,
      NULLIF(TRIM(country), '') AS country,
      CASE WHEN invoice_no LIKE 'C%' THEN TRUE ELSE FALSE END AS is_cancelled,
      CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE NULL END AS line_revenue_valid
    FROM retail
  ),
  invoices AS (
    SELECT
      invoice_no,
      country,
      SUM(line_revenue_valid) AS invoice_total
    FROM base
    WHERE is_cancelled = FALSE
      AND line_revenue_valid IS NOT NULL
      AND country IS NOT NULL
    GROUP BY invoice_no, country
  )
  SELECT
    country,
    SUM(invoice_total) AS total_revenue,
    AVG(invoice_total) AS avg_order_value,
    COUNT(DISTINCT invoice_no) AS total_invoices
  FROM invoices
  GROUP BY country
  ORDER BY total_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- ============================================================
-- INSIGHT 6 (DEEP): Cancellations deep dive (rate over time + geo + order value)
-- ============================================================

-- I6-A. Cancellation summary KPI (invoice-level)
\o cancellation_summary.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      MAX(CASE WHEN invoice_no LIKE 'C%' THEN 1 ELSE 0 END) AS is_cancelled,
      SUM(CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE 0 END) AS order_value_estimate
    FROM retail
    GROUP BY invoice_no
  )
  SELECT
    COUNT(*) AS total_invoices,
    SUM(is_cancelled) AS cancelled_invoices,
    ROUND(SUM(is_cancelled)::numeric / COUNT(*) * 100, 2) AS cancellation_rate_pct,
    SUM(CASE WHEN is_cancelled = 1 THEN order_value_estimate ELSE 0 END) AS cancelled_value_estimate
  FROM invoices
) TO STDOUT WITH CSV HEADER;
\o

-- I6-B. Cancellation rate by month (invoice-level)
\o cancellation_by_month.csv
COPY (
  WITH inv AS (
    SELECT
      TO_CHAR(DATE_TRUNC('month', invoice_date::timestamp), 'YYYYMM') AS yyyymm,
      invoice_no,
      MAX(CASE WHEN invoice_no LIKE 'C%' THEN 1 ELSE 0 END) AS is_cancelled
    FROM retail
    GROUP BY 1,2
  )
  SELECT
    yyyymm,
    COUNT(*) AS invoices,
    SUM(is_cancelled) AS cancelled_invoices,
    ROUND(SUM(is_cancelled)::numeric / COUNT(*) * 100, 2) AS cancellation_rate_pct
  FROM inv
  GROUP BY yyyymm
  ORDER BY yyyymm
) TO STDOUT WITH CSV HEADER;
\o

-- I6-C. Cancellation rate by country (invoice-level, filter tiny markets)
\o cancellation_by_country.csv
COPY (
  WITH inv AS (
    SELECT
      NULLIF(TRIM(country), '') AS country,
      invoice_no,
      MAX(CASE WHEN invoice_no LIKE 'C%' THEN 1 ELSE 0 END) AS is_cancelled
    FROM retail
    GROUP BY 1,2
  )
  SELECT
    country,
    COUNT(*) AS invoices,
    SUM(is_cancelled) AS cancelled_invoices,
    ROUND(SUM(is_cancelled)::numeric / COUNT(*) * 100, 2) AS cancellation_rate_pct
  FROM inv
  WHERE country IS NOT NULL
  GROUP BY country
  HAVING COUNT(*) >= 50
  ORDER BY cancellation_rate_pct DESC
) TO STDOUT WITH CSV HEADER;
\o

-- I6-D. Cancellation rate by order value bucket (invoice-level diagnostic)
\o cancellation_by_order_value_bucket.csv
COPY (
  WITH inv AS (
    SELECT
      invoice_no,
      MAX(CASE WHEN invoice_no LIKE 'C%' THEN 1 ELSE 0 END) AS is_cancelled,
      SUM(CASE WHEN quantity > 0 AND unit_price > 0 THEN quantity * unit_price ELSE 0 END) AS order_value
    FROM retail
    GROUP BY invoice_no
  ),
  bucketed AS (
    SELECT
      CASE
        WHEN order_value < 50 THEN '<$50'
        WHEN order_value < 100 THEN '$50-$99'
        WHEN order_value < 250 THEN '$100-$249'
        WHEN order_value < 500 THEN '$250-$499'
        WHEN order_value < 1000 THEN '$500-$999'
        ELSE '$1000+'
      END AS order_value_bucket,
      is_cancelled
    FROM inv
  )
  SELECT
    order_value_bucket,
    COUNT(*) AS invoices,
    SUM(is_cancelled) AS cancelled_invoices,
    ROUND(SUM(is_cancelled)::numeric / COUNT(*) * 100, 2) AS cancellation_rate_pct
  FROM bucketed
  GROUP BY order_value_bucket
  ORDER BY
    CASE order_value_bucket
      WHEN '<$50' THEN 1
      WHEN '$50-$99' THEN 2
      WHEN '$100-$249' THEN 3
      WHEN '$250-$499' THEN 4
      WHEN '$500-$999' THEN 5
      ELSE 6
    END
) TO STDOUT WITH CSV HEADER;
\o

\pset format aligned
\pset footer on
