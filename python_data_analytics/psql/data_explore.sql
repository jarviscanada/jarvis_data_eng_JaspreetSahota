-- Show table schema 
\d+ retail;

-- Q1. Show first 10 rows
SELECT * FROM retail LIMIT 10;

-- Q2. Check # of records
SELECT COUNT(*) AS total_records
FROM retail;

-- Q3. Number of clients (unique client ID)
SELECT COUNT(DISTINCT customer_id) AS total_clients
FROM retail;

-- Q4. Invoice date range (e.g. max/min dates)
SELECT
   MIN(invoice_date) AS earliest_invoice_date,
   MAX(invoice_date) AS latest_invoice_date
FROM retail;

-- Q5. Number of SKU/merchants (e.g. unique stock code)
SELECT COUNT(DISTINCT stock_code) AS total_skus
FROM retail;

-- Q6. Calculate average invoice amount excluding invoices with a negative amount (e.g. cancelled orders have negative amount)
SELECT AVG(invoice_total) AS avg_invoice_amount
FROM (
   SELECT
      invoice_no,
      SUM(quantity * unit_price) AS invoice_total
   FROM retail
   GROUP BY invoice_no
   HAVING SUM(quantity * unit_price) > 0
);

-- Q7. Calculate total revenue (e.g. sum of unit_price * quantity)
SELECT SUM(unit_price * quantity) AS total_revenue
FROM retail;

-- Q8. Calculate total revenue by YYYYMM
SELECT
   TO_CHAR(invoice_date, 'YYYYMM') AS year_month,
   SUM(unit_price * quantity) AS total_revenue
FROM retail
GROUP BY TO_CHAR(invoice_date, 'YYYYMM')
ORDER BY year_month;