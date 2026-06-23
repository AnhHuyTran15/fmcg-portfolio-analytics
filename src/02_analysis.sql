/*
================================================================================
 FMCG Sales — Strategic Analysis Layer
================================================================================
 Strategic objective:
   Translate cleaned transaction data into management-ready KPIs that answer:
     1. How much are we selling, and at what discount cost?
     2. Which categories and SKUs drive commercial value?
     3. Which sales reps deliver the highest ROI?

 Prerequisites:
   Run 01_data_cleaning.sql logic inline (CTE block below) or materialize
   cleaned data into a view/table for production use.

 Database : xomdata_dataset
 Schema   : fmcg_sales
================================================================================
*/

-- =============================================================================
-- Reuse cleaning pipeline (same CTEs as 01_data_cleaning.sql)
-- In production, replace this block with: SELECT * FROM vw_fmcg_sales_clean
-- =============================================================================
WITH product_standardized AS (
    SELECT
        p.product_id,
        p.product_name,
        p.price                                              AS unit_price,
        p.category_id,
        p.product_class,
        p.vitality_days,
        NULLIF(LTRIM(RTRIM(p.is_allergic)), 'Unknown')       AS is_allergic_clean,
        NULLIF(LTRIM(RTRIM(p.resistant)), 'Unknown')         AS resistant_clean
    FROM fmcg_sales.products AS p
    WHERE p.price IS NOT NULL AND p.price > 0
        AND p.category_id IS NOT NULL
        AND LTRIM(RTRIM(p.product_name)) <> ''
),

sales_validated AS (
    SELECT
        s.sales_id, s.salesperson_id, s.customer_id, s.product_id,
        s.quantity, s.discount, s.total_price, s.sales_date, s.transaction_number
    FROM fmcg_sales.sales AS s
    WHERE s.salesperson_id IS NOT NULL AND s.customer_id IS NOT NULL
        AND s.product_id IS NOT NULL AND s.quantity > 0
        AND s.discount IS NOT NULL AND s.discount BETWEEN 0 AND 1
),

sales_clean AS (
    SELECT
        sv.sales_id,
        sv.salesperson_id,
        sv.customer_id,
        sv.product_id,
        sv.quantity,
        sv.discount,
        sv.sales_date,
        sv.transaction_number,
        ps.product_name,
        ps.category_id,
        ps.product_class,
        ps.vitality_days,
        CAST(sv.quantity * ps.unit_price AS DECIMAL(18, 4))                    AS gross_list_value,
        CAST(sv.quantity * ps.unit_price * sv.discount AS DECIMAL(18, 4))      AS discount_amount,
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS DECIMAL(18, 4)) AS line_revenue,
        CASE WHEN sv.sales_date IS NULL THEN 1 ELSE 0 END                      AS is_missing_sales_date,
        CAST(sv.sales_date AS DATE)                                              AS sales_day
    FROM sales_validated AS sv
    INNER JOIN product_standardized AS ps ON sv.product_id = ps.product_id
),

-- Time-series subset: exclude rows with missing dates for period-based KPIs
sales_dated AS (
    SELECT * FROM sales_clean WHERE is_missing_sales_date = 0
),

-- =============================================================================
-- KPI 1: kpi_overall
-- Management question: "What is our commercial headline performance?"
-- Metrics: Gross Revenue, Units Sold, Discount Rate, AOV
-- =============================================================================
kpi_overall AS (
    SELECT
        SUM(line_revenue)                                                       AS gross_revenue,
        SUM(quantity)                                                           AS units_sold,
        SUM(discount_amount) / NULLIF(SUM(gross_list_value), 0)                 AS discount_rate,
        SUM(line_revenue) / NULLIF(COUNT(DISTINCT transaction_number), 0)      AS avg_order_value,
        COUNT(DISTINCT transaction_number)                                      AS total_orders,
        MIN(sales_day)                                                          AS period_start,
        MAX(sales_day)                                                          AS period_end
    FROM sales_dated
),

-- =============================================================================
-- KPI 2: kpi_by_category
-- Management question: "Where is our revenue concentrated — portfolio risk?"
-- Metrics: Category revenue, mix %, discount rate by category
-- =============================================================================
kpi_by_category AS (
    SELECT
        c.category_id,
        c.category_name,
        SUM(sd.line_revenue)                                                    AS category_revenue,
        SUM(sd.quantity)                                                        AS category_units,
        SUM(sd.line_revenue) / NULLIF(SUM(SUM(sd.line_revenue)) OVER (), 0)     AS category_mix_pct,
        SUM(sd.discount_amount) / NULLIF(SUM(sd.gross_list_value), 0)           AS category_discount_rate
    FROM sales_dated AS sd
    INNER JOIN fmcg_sales.categories AS c ON sd.category_id = c.category_id
    GROUP BY c.category_id, c.category_name
),

-- =============================================================================
-- KPI 3: kpi_sku_performance
-- Management question: "Which SKUs win on revenue and velocity?"
-- Metrics: Revenue, units, sales velocity (units per active selling day)
-- =============================================================================
sku_daily_units AS (
    SELECT
        product_id,
        product_name,
        category_id,
        sales_day,
        SUM(quantity) AS daily_units
    FROM sales_dated
    GROUP BY product_id, product_name, category_id, sales_day
),

kpi_sku_performance AS (
    SELECT
        sd.product_id,
        sd.product_name,
        sd.category_id,
        SUM(sd.line_revenue)                                                    AS sku_revenue,
        SUM(sd.quantity)                                                        AS sku_units,
        SUM(sd.quantity) / NULLIF(COUNT(DISTINCT sd.sales_day), 0)              AS sales_velocity,
        SUM(sd.discount_amount) / NULLIF(SUM(sd.gross_list_value), 0)           AS sku_discount_rate,
        MAX(sd.vitality_days)                                                   AS vitality_days
    FROM sales_dated AS sd
    GROUP BY sd.product_id, sd.product_name, sd.category_id
),

-- =============================================================================
-- KPI 4: kpi_sales_rep
-- Management question: "Which reps deliver the best commercial ROI?"
-- Metrics: Rep revenue, units, revenue per tenure month
-- Note: salesperson_id joins to employees.employee_id
-- =============================================================================
kpi_sales_rep AS (
    SELECT
        sd.salesperson_id,
        e.first_name,
        e.last_name,
        e.hire_date,
        SUM(sd.line_revenue)                                                    AS rep_revenue,
        SUM(sd.quantity)                                                        AS rep_units,
        COUNT(DISTINCT sd.transaction_number)                                   AS rep_orders,
        DATEDIFF(MONTH, e.hire_date, MAX(sd.sales_day))                       AS tenure_months,
        SUM(sd.line_revenue)
            / NULLIF(DATEDIFF(MONTH, e.hire_date, MAX(sd.sales_day)), 0)      AS rep_roi_revenue_per_month
    FROM sales_dated AS sd
    INNER JOIN fmcg_sales.employees AS e ON sd.salesperson_id = e.employee_id
    GROUP BY sd.salesperson_id, e.first_name, e.last_name, e.hire_date
)

-- =============================================================================
-- OUTPUT: Select the KPI block you need for your deliverable
-- Uncomment one section at a time, or build separate queries per dashboard tile
-- =============================================================================

-- Overall commercial headline
SELECT 'OVERALL' AS kpi_section, * FROM kpi_overall;

-- Category mix and discount discipline
-- SELECT 'BY_CATEGORY' AS kpi_section, * FROM kpi_by_category ORDER BY category_revenue DESC;

-- Top SKUs by revenue (assortment decisions)
-- SELECT TOP 20 'SKU_PERFORMANCE' AS kpi_section, * FROM kpi_sku_performance ORDER BY sku_revenue DESC;

-- Top sales reps by monthly revenue ROI
-- SELECT TOP 20 'SALES_REP' AS kpi_section, * FROM kpi_sales_rep ORDER BY rep_roi_revenue_per_month DESC;
