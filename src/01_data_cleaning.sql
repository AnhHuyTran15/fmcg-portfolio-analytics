/*
================================================================================
 FMCG Sales — Data Cleaning Layer
================================================================================
 Strategic objective:
   Establish a trusted analytical layer for commercial KPIs (revenue, margin,
   velocity, rep ROI) by standardizing product attributes and deriving reliable
   line-level revenue from catalog prices.

 Database : xomdata_dataset
 Schema   : fmcg_sales
 Tables   : sales (fact), products (dimension)
 Pattern  : Read-only CTE pipeline — no writes to source tables

 Business context:
   - total_price in sales is often 0 → revenue must be derived
   - ~1% of rows have NULL sales_date → flag, don't silently drop
   - "Unknown" in product categoricals → normalize to NULL for clean segments
================================================================================
*/

-- =============================================================================
-- CTE 1: product_standardized
-- Why: Product master data feeds every revenue calculation. Categorical noise
--      ("Unknown") creates false segments in compliance and assortment reports.
-- =============================================================================
WITH product_standardized AS (
    SELECT
        p.product_id,
        p.product_name,
        p.price                                              AS unit_price,
        p.category_id,
        p.product_class,
        p.modify_date,
        p.vitality_days,
        -- Standardize allergen flag: "Unknown" is not a business category
        NULLIF(LTRIM(RTRIM(p.is_allergic)), 'Unknown')       AS is_allergic_clean,
        -- Standardize durability flag for segmentation
        NULLIF(LTRIM(RTRIM(p.resistant)), 'Unknown')         AS resistant_clean
    FROM fmcg_sales.products AS p
    WHERE
        p.price IS NOT NULL
        AND p.price > 0
        AND p.category_id IS NOT NULL
        AND LTRIM(RTRIM(p.product_name)) <> ''
),

-- =============================================================================
-- CTE 2: sales_validated
-- Why: Invalid grain rows inflate or deflate volume KPIs before revenue math.
--      We keep structural integrity checks upstream so downstream KPIs are honest.
-- =============================================================================
sales_validated AS (
    SELECT
        s.sales_id,
        s.salesperson_id,
        s.customer_id,
        s.product_id,
        s.quantity,
        s.discount,
        s.total_price,
        s.sales_date,
        s.transaction_number
    FROM fmcg_sales.sales AS s
    WHERE
        s.salesperson_id IS NOT NULL
        AND s.customer_id IS NOT NULL
        AND s.product_id IS NOT NULL
        AND s.quantity IS NOT NULL
        AND s.quantity > 0
        AND s.discount IS NOT NULL
        AND s.discount >= 0
        AND s.discount <= 1          -- discount stored as fraction (0.2 = 20%)
),

-- =============================================================================
-- CTE 3: sales_enriched
-- Why: Join catalog price to fix zero total_price. Derive line_revenue so
--      Gross Revenue and Discount Rate KPIs reflect commercial reality.
--      Strategic tie-in: leadership cannot act on P&L built on zero totals.
-- =============================================================================
sales_enriched AS (
    SELECT
        sv.sales_id,
        sv.salesperson_id,
        sv.customer_id,
        sv.product_id,
        sv.quantity,
        sv.discount,
        sv.total_price,
        sv.sales_date,
        sv.transaction_number,

        -- Product attributes from standardized catalog
        ps.product_name,
        ps.unit_price,
        ps.category_id,
        ps.product_class,
        ps.vitality_days,
        ps.is_allergic_clean,
        ps.resistant_clean,

        -- Pre-discount line value (list price basis for discount leakage analysis)
        CAST(sv.quantity * ps.unit_price AS DECIMAL(18, 4)) AS gross_list_value,

        -- Absolute discount given on this line
        CAST(sv.quantity * ps.unit_price * sv.discount AS DECIMAL(18, 4)) AS discount_amount,

        -- Net line revenue: primary metric for all commercial KPIs
        CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS DECIMAL(18, 4)) AS line_revenue,

        -- Audit trail: document how revenue was calculated
        CASE
            WHEN sv.total_price IS NOT NULL AND sv.total_price > 0
                THEN 'RAW_TOTAL_PRICE'
            ELSE 'DERIVED_FROM_CATALOG'
        END AS revenue_source
    FROM sales_validated AS sv
    INNER JOIN product_standardized AS ps
        ON sv.product_id = ps.product_id
),

-- =============================================================================
-- CTE 4: sales_flagged
-- Why: Preserve all commercially valid rows but flag date gaps explicitly.
--      Time-series KPIs (velocity, monthly revenue) must exclude flagged rows
--      by design — not by accident.
-- =============================================================================
sales_flagged AS (
    SELECT
        se.*,
        CASE WHEN se.sales_date IS NULL THEN 1 ELSE 0 END AS is_missing_sales_date,
        CAST(se.sales_date AS DATE)                         AS sales_day
    FROM sales_enriched AS se
),

-- =============================================================================
-- CTE 5: data_quality_summary
-- Why: Give analysts a single-row health check before building dashboards.
--      Surfaces orphan rate and revenue derivation mix for stakeholder trust.
-- =============================================================================
data_quality_summary AS (
    SELECT
        COUNT(*)                                                    AS total_clean_rows,
        SUM(is_missing_sales_date)                                  AS rows_missing_date,
        SUM(CASE WHEN revenue_source = 'DERIVED_FROM_CATALOG' THEN 1 ELSE 0 END) AS rows_derived_revenue,
        SUM(CASE WHEN revenue_source = 'RAW_TOTAL_PRICE' THEN 1 ELSE 0 END)      AS rows_raw_revenue,
        SUM(line_revenue)                                           AS total_derived_revenue,
        SUM(quantity)                                               AS total_units
    FROM sales_flagged
)

-- =============================================================================
-- OUTPUT: Clean analytical layer (line-item grain)
-- Use this result set as the input layer for 02_analysis.sql KPI queries.
-- =============================================================================
SELECT
    sales_id,
    salesperson_id,
    customer_id,
    product_id,
    product_name,
    category_id,
    product_class,
    vitality_days,
    is_allergic_clean,
    resistant_clean,
    quantity,
    discount,
    unit_price,
    gross_list_value,
    discount_amount,
    line_revenue,
    revenue_source,
    total_price,
    sales_date,
    sales_day,
    is_missing_sales_date,
    transaction_number
FROM sales_flagged;

/*
-- Optional: Uncomment to review data quality summary instead of detail rows
SELECT * FROM data_quality_summary;
*/
