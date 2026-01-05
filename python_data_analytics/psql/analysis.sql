-- Analysis Exports (CSV outputs for slide charts/tables)
-- Run: psql -h localhost -p 5432 -U postgres postgres -f analysis.sql
-- Note: CSVs will be overwritten if they already exist.

\pset footer off
\pset format csv

-- A1. Customer revenue table (revenue-generating customers only)
\o customer_revenue.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      customer_id,
      SUM(quantity * unit_price) AS invoice_total
    FROM retail
    WHERE customer_id IS NOT NULL
    GROUP BY invoice_no, customer_id
  )
  SELECT
    customer_id,
    SUM(invoice_total) AS customer_revenue
  FROM invoices
  WHERE invoice_total > 0
  GROUP BY customer_id
  ORDER BY customer_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- A2. Customer Pareto curve (customer share vs cumulative revenue share)
\o customer_pareto.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      customer_id,
      SUM(quantity * unit_price) AS invoice_total
    FROM retail
    WHERE customer_id IS NOT NULL
    GROUP BY invoice_no, customer_id
  ),
  customer_rev AS (
    SELECT
      customer_id,
      SUM(invoice_total) AS customer_revenue
    FROM invoices
    WHERE invoice_total > 0
    GROUP BY customer_id
  ),
  ranked AS (
    SELECT
      customer_id,
      customer_revenue,
      ROW_NUMBER() OVER (ORDER BY customer_revenue DESC) AS rn,
      COUNT(*) OVER () AS total_customers,
      SUM(customer_revenue) OVER () AS total_revenue,
      SUM(customer_revenue) OVER (ORDER BY customer_revenue DESC) AS cum_revenue
    FROM customer_rev
  )
  SELECT
    rn,
    total_customers,
    customer_id,
    customer_revenue,
    (rn::numeric / total_customers) AS customer_share,
    (cum_revenue / total_revenue) AS cum_revenue_share
  FROM ranked
  ORDER BY rn
) TO STDOUT WITH CSV HEADER;
\o

-- A3. Top 10 SKUs by revenue
\o top10_skus.csv
COPY (
  SELECT
    stock_code,
    SUM(quantity * unit_price) AS sku_revenue
  FROM retail
  GROUP BY stock_code
  HAVING SUM(quantity * unit_price) > 0
  ORDER BY sku_revenue DESC
  LIMIT 10
) TO STDOUT WITH CSV HEADER;
\o

-- A4. Top 10 SKUs by revenue (with most common description)
\o top10_skus_with_description.csv
COPY (
  WITH sku_rev AS (
    SELECT
      stock_code,
      SUM(quantity * unit_price) AS sku_revenue
    FROM retail
    GROUP BY stock_code
    HAVING SUM(quantity * unit_price) > 0
  ),
  top10 AS (
    SELECT
      stock_code,
      sku_revenue
    FROM sku_rev
    ORDER BY sku_revenue DESC
    LIMIT 10
  ),
  sku_desc AS (
    SELECT
      r.stock_code,
      r.description,
      COUNT(*) AS freq,
      ROW_NUMBER() OVER (
        PARTITION BY r.stock_code
        ORDER BY COUNT(*) DESC, r.description
      ) AS rn
    FROM retail r
    JOIN top10 t ON t.stock_code = r.stock_code
    WHERE r.description IS NOT NULL
      AND TRIM(r.description) <> ''
    GROUP BY r.stock_code, r.description
  )
  SELECT
    t.stock_code,
    d.description,
    t.sku_revenue
  FROM top10 t
  LEFT JOIN sku_desc d
    ON d.stock_code = t.stock_code
   AND d.rn = 1
  ORDER BY t.sku_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- A5. Top 10 SKUs by quantity sold (with most common description)
\o top10_skus_by_quantity_with_description.csv
COPY (
  WITH sku_qty AS (
    SELECT
      stock_code,
      SUM(quantity) AS total_quantity_sold
    FROM retail
    WHERE quantity > 0
    GROUP BY stock_code
  ),
  top10 AS (
    SELECT
      stock_code,
      total_quantity_sold
    FROM sku_qty
    ORDER BY total_quantity_sold DESC
    LIMIT 10
  ),
  sku_desc AS (
    SELECT
      r.stock_code,
      r.description,
      COUNT(*) AS freq,
      ROW_NUMBER() OVER (
        PARTITION BY r.stock_code
        ORDER BY COUNT(*) DESC, r.description
      ) AS rn
    FROM retail r
    JOIN top10 t ON t.stock_code = r.stock_code
    WHERE r.description IS NOT NULL
      AND TRIM(r.description) <> ''
    GROUP BY r.stock_code, r.description
  )
  SELECT
    t.stock_code,
    d.description,
    t.total_quantity_sold
  FROM top10 t
  LEFT JOIN sku_desc d
    ON d.stock_code = t.stock_code
   AND d.rn = 1
  ORDER BY t.total_quantity_sold DESC
) TO STDOUT WITH CSV HEADER;
\o

-- A6. SKU Pareto curve (SKU share vs cumulative revenue share)
\o sku_pareto.csv
COPY (
  WITH sku_rev AS (
    SELECT
      stock_code,
      SUM(quantity * unit_price) AS sku_revenue
    FROM retail
    GROUP BY stock_code
    HAVING SUM(quantity * unit_price) > 0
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

-- A7. Monthly revenue (YYYYMM)
\o monthly_revenue.csv
COPY (
  SELECT
    TO_CHAR(invoice_date, 'YYYYMM') AS yyyymm,
    SUM(quantity * unit_price) AS revenue
  FROM retail
  GROUP BY TO_CHAR(invoice_date, 'YYYYMM')
  ORDER BY yyyymm
) TO STDOUT WITH CSV HEADER;
\o

-- A8. Monthly revenue + month-over-month growth rate
\o monthly_revenue_mom.csv
COPY (
  WITH monthly AS (
    SELECT
      TO_CHAR(invoice_date, 'YYYYMM') AS yyyymm,
      SUM(quantity * unit_price) AS revenue
    FROM retail
    GROUP BY TO_CHAR(invoice_date, 'YYYYMM')
  ),
  calc AS (
    SELECT
      yyyymm,
      revenue,
      LAG(revenue) OVER (ORDER BY yyyymm) AS prev_month_revenue
    FROM monthly
  )
  SELECT
    yyyymm,
    revenue,
    CASE
      WHEN prev_month_revenue IS NULL OR prev_month_revenue = 0 THEN NULL
      ELSE (revenue - prev_month_revenue) / prev_month_revenue
    END AS mom_growth_rate
  FROM calc
  ORDER BY yyyymm
) TO STDOUT WITH CSV HEADER;
\o

-- A9. Country metrics (total revenue, AOV, invoice count)
\o country_metrics.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      country,
      SUM(quantity * unit_price) AS invoice_total
    FROM retail
    GROUP BY invoice_no, country
  )
  SELECT
    country,
    SUM(invoice_total) AS total_revenue,
    AVG(invoice_total) FILTER (WHERE invoice_total > 0) AS avg_order_value,
    COUNT(*) AS total_invoices
  FROM invoices
  GROUP BY country
  ORDER BY total_revenue DESC
) TO STDOUT WITH CSV HEADER;
\o

-- A10. Cancellation summary (count, rate, and revenue lost)
\o cancellation_summary.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      SUM(quantity * unit_price) AS invoice_total
    FROM retail
    GROUP BY invoice_no
  )
  SELECT
    COUNT(*) AS total_invoices,
    COUNT(*) FILTER (WHERE invoice_total < 0) AS cancelled_invoices,
    ROUND((COUNT(*) FILTER (WHERE invoice_total < 0))::numeric / COUNT(*) * 100, 2) AS cancellation_rate_pct,
    SUM(invoice_total) FILTER (WHERE invoice_total < 0) AS cancelled_revenue_total
  FROM invoices
) TO STDOUT WITH CSV HEADER;
\o

-- A11. Cancellation rate by country
\o cancellation_by_country.csv
COPY (
  WITH invoices AS (
    SELECT
      invoice_no,
      country,
      SUM(quantity * unit_price) AS invoice_total
    FROM retail
    GROUP BY invoice_no, country
  ),
  country_rates AS (
    SELECT
      country,
      COUNT(*) AS invoices,
      COUNT(*) FILTER (WHERE invoice_total < 0) AS cancelled_invoices
    FROM invoices
    GROUP BY country
  )
  SELECT
    country,
    invoices,
    cancelled_invoices,
    ROUND(cancelled_invoices::numeric / invoices * 100, 2) AS cancellation_rate_pct
  FROM country_rates
  ORDER BY cancellation_rate_pct DESC
) TO STDOUT WITH CSV HEADER;
\o

-- A12. Gross vs Net revenue (gross = positive lines only; net = includes returns/cancellations)
\o revenue_gross_net.csv
COPY (
  SELECT
    SUM(CASE WHEN quantity * unit_price > 0 THEN quantity * unit_price ELSE 0 END) AS gross_revenue,
    SUM(quantity * unit_price) AS net_revenue
  FROM retail
) TO STDOUT WITH CSV HEADER;
\o

\pset format aligned
\pset footer on
