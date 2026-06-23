/*
================================================================================
 ANALYSIS 3 — Customer Cohort: first-purchase month → return rate
 See 03_portfolio_deep_dive.sql header for context.
 Data window: Jan–May 2018
================================================================================
*/

WITH sales_validated AS (
    SELECT s.customer_id, s.sales_date, s.transaction_number
    FROM fmcg_sales.sales AS s
    WHERE s.customer_id IS NOT NULL AND s.sales_date IS NOT NULL
),

customer_monthly_activity AS (
    SELECT
        customer_id,
        DATEFROMPARTS(YEAR(sales_date), MONTH(sales_date), 1) AS sales_month,
        COUNT(DISTINCT transaction_number) AS orders_in_month
    FROM sales_validated
    GROUP BY customer_id, DATEFROMPARTS(YEAR(sales_date), MONTH(sales_date), 1)
),

customer_first_purchase AS (
    SELECT customer_id, MIN(sales_month) AS cohort_month
    FROM customer_monthly_activity
    GROUP BY customer_id
),

cohort_activity AS (
    SELECT
        cfp.cohort_month,
        cma.customer_id,
        DATEDIFF(MONTH, cfp.cohort_month, cma.sales_month) AS months_since_first_purchase,
        cma.orders_in_month
    FROM customer_first_purchase AS cfp
    INNER JOIN customer_monthly_activity AS cma ON cfp.customer_id = cma.customer_id
),

cohort_sizes AS (
    SELECT cohort_month, COUNT(DISTINCT customer_id) AS cohort_customers
    FROM customer_first_purchase
    GROUP BY cohort_month
),

cohort_return AS (
    SELECT
        cohort_month,
        months_since_first_purchase,
        COUNT(DISTINCT customer_id) AS active_customers,
        SUM(orders_in_month)        AS total_orders
    FROM cohort_activity
    GROUP BY cohort_month, months_since_first_purchase
)

SELECT
    cr.cohort_month,
    cr.months_since_first_purchase,
    cs.cohort_customers,
    cr.active_customers,
    CAST(cr.active_customers * 100.0 / NULLIF(cs.cohort_customers, 0) AS DECIMAL(6, 2)) AS return_rate_pct,
    cr.total_orders,
    CASE
        WHEN cr.months_since_first_purchase = 0 THEN 'Acquisition Month'
        WHEN cr.active_customers * 1.0 / NULLIF(cs.cohort_customers, 0) >= 0.30
            THEN 'Strong Retention — sustain CRM spend'
        WHEN cr.active_customers * 1.0 / NULLIF(cs.cohort_customers, 0) < 0.15
            THEN 'Weak Retention — cut acquisition discounting'
        ELSE 'Moderate Retention — test win-back campaigns'
    END AS cohort_health_flag
FROM cohort_return AS cr
INNER JOIN cohort_sizes AS cs ON cr.cohort_month = cs.cohort_month
ORDER BY cr.cohort_month, cr.months_since_first_purchase;
