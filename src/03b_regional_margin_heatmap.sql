/*
================================================================================
 ANALYSIS 2 — Regional Margin Heatmap (city-level)
 See 03_portfolio_deep_dive.sql header for cost assumptions.
================================================================================
*/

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
    SELECT s.sales_id, s.customer_id, s.product_id, s.quantity, s.discount, s.sales_date
    FROM fmcg_sales.sales AS s
    WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
        AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1 AND s.sales_date IS NOT NULL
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
        SUM(cs.line_revenue)      AS city_revenue,
        SUM(cs.line_profit)       AS city_profit,
        SUM(cs.cogs)              AS city_cogs,
        SUM(cs.selling_expense)   AS city_selling_expense,
        SUM(cs.logistics_expense) AS city_logistics_expense,
        SUM(cs.line_profit) / NULLIF(SUM(cs.line_revenue), 0) AS net_margin_pct
    FROM city_sales AS cs
    GROUP BY cs.city_id, cs.city_name, cs.country_name
),

city_benchmarks AS (
    SELECT
        ck.*,
        b.revenue_p75,
        b.margin_median
    FROM city_kpi AS ck
    CROSS JOIN (
        SELECT
            PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY city_revenue)  AS revenue_p75,
            PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY net_margin_pct) AS margin_median
        FROM city_kpi
    ) AS b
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
