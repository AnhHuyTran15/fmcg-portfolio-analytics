/*
================================================================================
 BCG Matrix Inputs — SKU growth vs. share proxies
================================================================================
 Strategic objective:
   Feed Slide 2 (BCG) with relative share and growth metrics per SKU.
   True market share is proxied by SKU units as % of category units.

 Variables for scatter/bubble chart:
   X = relative_share_index (sku_units / category avg units)
   Y = unit_growth_pct (latest month vs. first month in window)
   Size = sku_profit
================================================================================
*/

WITH product_standardized AS (
    SELECT
        p.product_id,
        p.product_name,
        p.category_id,
        p.product_class,
        CAST(p.price * CASE p.product_class
            WHEN 'Low' THEN 0.68 WHEN 'Medium' THEN 0.62 WHEN 'High' THEN 0.52 ELSE 0.65
        END AS DECIMAL(18, 4)) AS unit_cost,
        p.price AS unit_price
    FROM fmcg_sales.products AS p
    WHERE p.price > 0
),

monthly_sku AS (
    SELECT
        sv.product_id,
        ps.product_name,
        ps.category_id,
        ps.product_class,
        DATEFROMPARTS(YEAR(sv.sales_date), MONTH(sv.sales_date), 1) AS sales_month,
        SUM(sv.quantity) AS monthly_units,
        SUM(CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS DECIMAL(18, 4))) AS monthly_revenue,
        SUM(CAST(
            sv.quantity * ps.unit_price * (1.0 - sv.discount)
            - sv.quantity * ps.unit_cost
            - sv.quantity * ps.unit_price * sv.discount
            - sv.quantity * ps.unit_price * (1.0 - sv.discount) * 0.08
        AS DECIMAL(18, 4))) AS monthly_profit
    FROM fmcg_sales.sales AS sv
    INNER JOIN product_standardized AS ps ON sv.product_id = ps.product_id
    WHERE sv.sales_date IS NOT NULL AND sv.quantity > 0
        AND sv.discount BETWEEN 0 AND 1
    GROUP BY sv.product_id, ps.product_name, ps.category_id, ps.product_class,
             DATEFROMPARTS(YEAR(sv.sales_date), MONTH(sv.sales_date), 1)
),

sku_totals AS (
    SELECT
        product_id,
        product_name,
        category_id,
        product_class,
        SUM(monthly_units)   AS sku_units,
        SUM(monthly_profit)  AS sku_profit
    FROM monthly_sku
    GROUP BY product_id, product_name, category_id, product_class
),

category_avg AS (
    SELECT
        category_id,
        AVG(CAST(sku_units AS FLOAT)) AS category_avg_units
    FROM sku_totals
    GROUP BY category_id
),

growth_calc AS (
    SELECT
        ms.product_id,
        MIN(CASE WHEN ms.sales_month = bounds.first_month THEN ms.monthly_units END) AS first_month_units,
        MAX(CASE WHEN ms.sales_month = bounds.last_month  THEN ms.monthly_units END) AS last_month_units
    FROM monthly_sku AS ms
    CROSS JOIN (
        SELECT MIN(sales_month) AS first_month, MAX(sales_month) AS last_month
        FROM monthly_sku
    ) AS bounds
    GROUP BY ms.product_id
),

bcg_with_medians AS (
    SELECT
        st.product_id,
        st.product_name,
        st.category_id,
        st.product_class,
        st.sku_units,
        st.sku_profit,
        st.sku_units / NULLIF(ca.category_avg_units, 0) AS relative_share_index,
        (gc.last_month_units - gc.first_month_units)
            / NULLIF(CAST(gc.first_month_units AS FLOAT), 0) AS unit_growth_pct
    FROM sku_totals AS st
    INNER JOIN category_avg AS ca ON st.category_id = ca.category_id
    INNER JOIN growth_calc AS gc ON st.product_id = gc.product_id
),

median_bounds AS (
    SELECT
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY relative_share_index) AS median_share,
        PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY unit_growth_pct)       AS median_growth
    FROM bcg_with_medians
),

bcg_inputs AS (
    SELECT
        b.*,
        m.median_share,
        m.median_growth
    FROM bcg_with_medians AS b
    CROSS JOIN median_bounds AS m
)

SELECT
    product_id,
    product_name,
    category_id,
    product_class,
    sku_units,
    sku_profit,
    CAST(relative_share_index AS DECIMAL(10, 4)) AS relative_share_index,
    CAST(unit_growth_pct * 100 AS DECIMAL(10, 2)) AS unit_growth_pct,
    CASE
        WHEN relative_share_index >= median_share AND unit_growth_pct >= median_growth THEN 'Star'
        WHEN relative_share_index >= median_share AND unit_growth_pct <  median_growth THEN 'Cash Cow'
        WHEN relative_share_index <  median_share AND unit_growth_pct >= median_growth THEN 'Question Mark'
        ELSE 'Dog'
    END AS bcg_quadrant
FROM bcg_inputs
ORDER BY sku_profit DESC;
