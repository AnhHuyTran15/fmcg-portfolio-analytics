/*
================================================================================
 FMCG Sales — Product Portfolio Health: Deep-Dive Analysis (Template 2)
================================================================================
 Strategic objective:
   Optimize operating costs by identifying profit concentration (Pareto),
   geography-driven margin leakage (regional heatmap), and cohort retention ROI.

 Database : xomdata_dataset | Schema : fmcg_sales

 ASSUMED COLUMNS (not in source — FMCG industry benchmarks):
   unit_cost by product_class:
     Low    = unit_price × 0.68  (32% gross margin — commodity)
     Medium = unit_price × 0.62  (38% gross margin — core assortment)
     High   = unit_price × 0.52  (48% gross margin — premium)
   selling_expense  = discount_amount (promotional leakage)
   logistics_expense = line_revenue × 8% (last-mile FMCG benchmark)

 Run ONE analysis block at a time (Analysis 1, 2, or 3).
================================================================================
*/


/* ############################################################################
   ANALYSIS 1 — PARETO (80/20): SKU profit concentration & burden SKUs
   Operating-cost goal: Redirect working capital from long-tail "burden" SKUs
   (low revenue + slow velocity) toward the vital few driving 80% of profit.
   ############################################################################ */

WITH product_standardized AS (
    SELECT
        p.product_id,
        p.product_name,
        p.price                                              AS unit_price,
        p.category_id,
        p.product_class,
        p.vitality_days,
        CAST(p.price * CASE p.product_class
            WHEN 'Low'    THEN 0.68
            WHEN 'Medium' THEN 0.62
            WHEN 'High'   THEN 0.52
            ELSE 0.65
        END AS DECIMAL(18, 4))                               AS unit_cost
    FROM fmcg_sales.products AS p
    WHERE p.price > 0 AND p.category_id IS NOT NULL
),

sales_validated AS (
    SELECT
        s.sales_id, s.customer_id, s.product_id, s.quantity, s.discount,
        s.sales_date, s.transaction_number
    FROM fmcg_sales.sales AS s
    WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
        AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1
        AND s.sales_date IS NOT NULL
),

line_profit AS (
    SELECT
        sv.product_id,
        ps.product_name,
        ps.category_id,
        ps.product_class,
        ps.vitality_days,
        sv.quantity,
        CAST(sv.sales_date AS DATE)                                          AS sales_day,
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS DECIMAL(18, 4)) AS line_revenue,
        CAST(sv.quantity * ps.unit_cost AS DECIMAL(18, 4))                    AS cogs,
        CAST(sv.quantity * ps.unit_price * sv.discount AS DECIMAL(18, 4))    AS selling_expense,
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) * 0.08 AS DECIMAL(18, 4)) AS logistics_expense
    FROM sales_validated AS sv
    INNER JOIN product_standardized AS ps ON sv.product_id = ps.product_id
),

sku_metrics AS (
    SELECT
        lp.product_id,
        lp.product_name,
        lp.category_id,
        lp.product_class,
        MAX(lp.vitality_days)                                               AS vitality_days,
        SUM(lp.line_revenue)                                                AS sku_revenue,
        SUM(lp.line_revenue - lp.cogs - lp.selling_expense - lp.logistics_expense) AS sku_profit,
        SUM(lp.quantity)                                                    AS sku_units,
        SUM(lp.quantity) / NULLIF(COUNT(DISTINCT lp.sales_day), 0)          AS sales_velocity,
        SUM(lp.cogs + lp.logistics_expense)                                 AS sku_operating_cost
    FROM line_profit AS lp
    GROUP BY lp.product_id, lp.product_name, lp.category_id, lp.product_class
),

portfolio_thresholds AS (
    -- KPI filter anchor: percentile cutoffs (SQL Server aggregate form)
    SELECT
        (SELECT PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY sku_revenue)
         FROM sku_metrics) AS revenue_p25,
        (SELECT PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY sales_velocity)
         FROM sku_metrics) AS velocity_p50
),

sku_ranked AS (
    SELECT
        sm.*,
        SUM(sm.sku_profit) OVER ()                                          AS total_portfolio_profit,
        SUM(sm.sku_profit) OVER (
            ORDER BY sm.sku_profit DESC
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        )                                                                   AS cumulative_profit,
        ROW_NUMBER() OVER (ORDER BY sm.sku_profit DESC)                     AS profit_rank
    FROM sku_metrics AS sm
),

sku_pareto AS (
    SELECT
        sr.*,
        pt.revenue_p25,
        pt.velocity_p50,
        CAST(sr.cumulative_profit / NULLIF(sr.total_portfolio_profit, 0) * 100
            AS DECIMAL(6, 2))                                               AS cumulative_profit_pct,
        CASE
            WHEN sr.cumulative_profit / NULLIF(sr.total_portfolio_profit, 0) <= 0.80
                THEN 'Vital Few (Top 80% Profit)'
            ELSE 'Long Tail (Remaining 20% Profit)'
        END                                                                 AS pareto_tier,
        CASE
            WHEN sr.sku_revenue <= pt.revenue_p25
                AND sr.sales_velocity < pt.velocity_p50
                THEN 'Burden SKU'
            ELSE 'Core / Growth SKU'
        END                                                                 AS burden_flag
    FROM sku_ranked AS sr
    CROSS JOIN portfolio_thresholds AS pt
)

SELECT
    product_id,
    product_name,
    category_id,
    product_class,
    sku_revenue,
    sku_profit,
    sku_units,
    sales_velocity,
    vitality_days,
    sku_operating_cost,
    profit_rank,
    cumulative_profit_pct,
    pareto_tier,
    burden_flag
FROM sku_pareto
ORDER BY profit_rank;


/* ############################################################################
   ANALYSIS 2 — REGIONAL MARGIN HEATMAP (city-level)
   Operating-cost goal: High-revenue / low-margin cities signal discount-heavy
   selling or expensive last-mile logistics — candidates for price review or
   route consolidation to reduce cost-to-serve.
   ############################################################################ */

/*
WITH product_standardized AS (
    SELECT
        p.product_id,
        p.price AS unit_price,
        CAST(p.price * CASE p.product_class
            WHEN 'Low' THEN 0.68 WHEN 'Medium' THEN 0.62 WHEN 'High' THEN 0.52 ELSE 0.65
        END AS DECIMAL(18, 4)) AS unit_cost
    FROM fmcg_sales.products AS p
    WHERE p.price > 0
),

sales_validated AS (
    SELECT s.sales_id, s.customer_id, s.product_id, s.quantity, s.discount,
           s.sales_date
    FROM fmcg_sales.sales AS s
    WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
        AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1
        AND s.sales_date IS NOT NULL
),

line_profit AS (
    SELECT
        sv.customer_id,
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS DECIMAL(18, 4)) AS line_revenue,
        CAST(sv.quantity * ps.unit_cost AS DECIMAL(18, 4)) AS cogs,
        CAST(sv.quantity * ps.unit_price * sv.discount AS DECIMAL(18, 4)) AS selling_expense,
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) * 0.08 AS DECIMAL(18, 4)) AS logistics_expense
    FROM sales_validated AS sv
    INNER JOIN product_standardized AS ps ON sv.product_id = ps.product_id
),

city_sales AS (
    SELECT
        lp.customer_id,
        lp.line_revenue,
        lp.line_revenue - lp.cogs - lp.selling_expense - lp.logistics_expense AS line_profit,
        lp.cogs,
        lp.selling_expense,
        lp.logistics_expense,
        ci.city_id,
        ci.city_name,
        co.country_name
    FROM line_profit AS lp
    INNER JOIN fmcg_sales.customers AS c  ON lp.customer_id = c.customer_id
    INNER JOIN fmcg_sales.cities    AS ci ON c.city_id      = ci.city_id
    LEFT  JOIN fmcg_sales.countries AS co ON ci.country_id  = co.country_id
),

city_kpi AS (
    SELECT
        cs.city_id,
        cs.city_name,
        cs.country_name,
        SUM(cs.line_revenue)        AS city_revenue,
        SUM(cs.line_profit)         AS city_profit,
        SUM(cs.cogs)                AS city_cogs,
        SUM(cs.selling_expense)     AS city_selling_expense,
        SUM(cs.logistics_expense)   AS city_logistics_expense,
        SUM(cs.line_profit) / NULLIF(SUM(cs.line_revenue), 0) AS net_margin_pct
    FROM city_sales AS cs
    GROUP BY cs.city_id, cs.city_name, cs.country_name
),

city_benchmarks AS (
    SELECT
        ck.*,
        PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY ck.city_revenue) OVER () AS revenue_p75,
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY ck.net_margin_pct) OVER () AS margin_median
    FROM city_kpi AS ck
)

SELECT
    city_id,
    city_name,
    country_name,
    city_revenue,
    city_profit,
    city_cogs,
    city_selling_expense,
    city_logistics_expense,
    CAST(net_margin_pct * 100 AS DECIMAL(6, 2)) AS net_margin_pct,
    CASE
        WHEN city_revenue >= revenue_p75 AND net_margin_pct < margin_median
            THEN 'High Revenue / Low Margin — Review pricing & logistics'
        WHEN city_revenue >= revenue_p75 AND net_margin_pct >= margin_median
            THEN 'High Revenue / Healthy Margin — Protect & scale'
        WHEN city_revenue < revenue_p75 AND net_margin_pct < margin_median
            THEN 'Low Revenue / Low Margin — Consolidate routes'
        ELSE 'Low Revenue / Acceptable Margin — Niche market'
    END AS heatmap_segment
FROM city_benchmarks
ORDER BY city_revenue DESC;
*/


/* ############################################################################
   ANALYSIS 3 — CUSTOMER COHORT: first-purchase month → return rate
   Operating-cost goal: If cohorts acquired in month X fail to return, CAC is
   wasted. Guides whether to cut acquisition promos or invest in retention CRM.
   Data window: Jan–May 2018 (time-series available in fmcg_sales.sales).
   ############################################################################ */

/*
WITH product_standardized AS (
    SELECT
        p.product_id,
        p.price AS unit_price,
        CAST(p.price * CASE p.product_class
            WHEN 'Low' THEN 0.68 WHEN 'Medium' THEN 0.62 WHEN 'High' THEN 0.52 ELSE 0.65
        END AS DECIMAL(18, 4)) AS unit_cost
    FROM fmcg_sales.products AS p
    WHERE p.price > 0
),

sales_validated AS (
    SELECT s.customer_id, s.product_id, s.quantity, s.discount,
           s.sales_date, s.transaction_number
    FROM fmcg_sales.sales AS s
    WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
        AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1
        AND s.sales_date IS NOT NULL
),

line_profit AS (
    SELECT
        sv.customer_id,
        sv.transaction_number,
        DATEFROMPARTS(YEAR(sv.sales_date), MONTH(sv.sales_date), 1) AS sales_month
    FROM sales_validated AS sv
    INNER JOIN product_standardized AS ps ON sv.product_id = ps.product_id
),

customer_first_purchase AS (
    SELECT customer_id, MIN(sales_month) AS cohort_month
    FROM line_profit
    GROUP BY customer_id
),

customer_monthly_activity AS (
    SELECT customer_id, sales_month,
           COUNT(DISTINCT transaction_number) AS orders_in_month
    FROM line_profit
    GROUP BY customer_id, sales_month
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
*/
