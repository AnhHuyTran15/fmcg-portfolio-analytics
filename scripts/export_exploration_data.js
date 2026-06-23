/**
 * Export exploration data from SQL Server for chart generation.
 * Run: node scripts/export_exploration_data.js
 */
const sql = require('mssql');
const fs = require('fs');
const path = require('path');
require('dotenv').config({ path: path.join(__dirname, '..', '.env') });

const config = {
  server: process.env.DB_SERVER,
  port: parseInt(process.env.DB_PORT || '1433', 10),
  database: process.env.DB_DATABASE,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  options: {
    encrypt: process.env.DB_ENCRYPT !== 'false',
    trustServerCertificate: process.env.DB_TRUST_SERVER_CERTIFICATE === 'true',
  },
  requestTimeout: 300000,
  connectionTimeout: 60000,
};

const PRODUCT_CTE = `
product_standardized AS (
    SELECT p.product_id, p.product_name, p.category_id, p.product_class,
           p.price AS unit_price,
           CAST(p.price * CASE p.product_class
               WHEN 'Low' THEN 0.68 WHEN 'Medium' THEN 0.62 WHEN 'High' THEN 0.52 ELSE 0.65
           END AS DECIMAL(18,4)) AS unit_cost
    FROM fmcg_sales.products p WHERE p.price > 0
)`;

async function main() {
  const pool = await sql.connect(config);

  const waterfall = await pool.request().query(`
    WITH ${PRODUCT_CTE},
    sales_validated AS (
        SELECT s.product_id, s.quantity, s.discount
        FROM fmcg_sales.sales s
        WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
          AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1 AND s.sales_date IS NOT NULL
    ),
    line_profit AS (
        SELECT
            CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) AS FLOAT) AS line_revenue,
            CAST(sv.quantity * ps.unit_cost AS FLOAT) AS cogs,
            CAST(sv.quantity * ps.unit_price * sv.discount AS FLOAT) AS selling_expense,
            CAST(sv.quantity * ps.unit_price * (1.0 - sv.discount) * 0.08 AS FLOAT) AS logistics_expense
        FROM sales_validated sv
        INNER JOIN product_standardized ps ON sv.product_id = ps.product_id
    )
    SELECT
        SUM(line_revenue) AS gross_revenue,
        SUM(cogs) AS total_cogs,
        SUM(line_revenue) - SUM(cogs) AS gross_profit,
        SUM(selling_expense) AS total_selling,
        SUM(logistics_expense) AS total_logistics,
        SUM(line_revenue - cogs - selling_expense - logistics_expense) AS net_profit
    FROM line_profit
  `);

  const pareto = await pool.request().query(`
    WITH ${PRODUCT_CTE},
    sales_validated AS (
        SELECT s.product_id, s.quantity, s.discount
        FROM fmcg_sales.sales s
        WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
          AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1 AND s.sales_date IS NOT NULL
    ),
    sku_profit AS (
        SELECT ps.product_name,
            SUM(CAST(sv.quantity*ps.unit_price*(1.0-sv.discount)-sv.quantity*ps.unit_cost
                -sv.quantity*ps.unit_price*sv.discount
                -sv.quantity*ps.unit_price*(1.0-sv.discount)*0.08 AS FLOAT)) AS sku_profit
        FROM sales_validated sv
        INNER JOIN product_standardized ps ON sv.product_id = ps.product_id
        GROUP BY ps.product_name
    ),
    ranked AS (
        SELECT product_name, sku_profit,
            SUM(sku_profit) OVER() AS total_profit,
            SUM(sku_profit) OVER(ORDER BY sku_profit DESC ROWS UNBOUNDED PRECEDING) AS cum_profit
        FROM sku_profit
    )
    SELECT TOP 30 product_name, sku_profit,
           cum_profit / NULLIF(total_profit, 0) * 100 AS cum_pct
    FROM ranked ORDER BY sku_profit DESC
  `);

  const paretoSummary = await pool.request().query(`
    WITH ${PRODUCT_CTE},
    sales_validated AS (
        SELECT s.product_id, s.quantity, s.discount, CAST(s.sales_date AS DATE) AS sales_day
        FROM fmcg_sales.sales s
        WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
          AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1 AND s.sales_date IS NOT NULL
    ),
    sku_metrics AS (
        SELECT sv.product_id,
            SUM(CAST(sv.quantity*ps.unit_price*(1.0-sv.discount) AS FLOAT)) AS sku_revenue,
            SUM(CAST(sv.quantity*ps.unit_price*(1.0-sv.discount)-sv.quantity*ps.unit_cost
                -sv.quantity*ps.unit_price*sv.discount
                -sv.quantity*ps.unit_price*(1.0-sv.discount)*0.08 AS FLOAT)) AS sku_profit,
            SUM(sv.quantity) / NULLIF(COUNT(DISTINCT sv.sales_day), 0) AS sales_velocity
        FROM sales_validated sv
        INNER JOIN product_standardized ps ON sv.product_id = ps.product_id
        GROUP BY sv.product_id
    ),
    ranked AS (
        SELECT *, SUM(sku_profit) OVER() AS total_profit,
            SUM(sku_profit) OVER(ORDER BY sku_profit DESC ROWS UNBOUNDED PRECEDING) / NULLIF(SUM(sku_profit) OVER(), 0) AS cum_pct
        FROM sku_metrics
    ),
  thresholds AS (
        SELECT
            (SELECT MIN(sku_revenue) FROM (SELECT TOP 25 PERCENT sku_revenue FROM sku_metrics ORDER BY sku_revenue) q) AS rev_p25,
            (SELECT MIN(sales_velocity) FROM (SELECT TOP 50 PERCENT sales_velocity FROM sku_metrics ORDER BY sales_velocity) q) AS vel_p50
    )
    SELECT
        (SELECT COUNT(*) FROM sku_metrics) AS total_skus,
        (SELECT COUNT(*) FROM ranked WHERE cum_pct <= 0.80) AS skus_for_80pct_profit,
        (SELECT COUNT(*) FROM sku_metrics sm CROSS JOIN thresholds t
         WHERE sm.sku_revenue <= t.rev_p25 AND sm.sales_velocity < t.vel_p50) AS burden_skus
  `);

  const cities = await pool.request().query(`
    WITH ${PRODUCT_CTE},
    sales_validated AS (
        SELECT s.customer_id, s.product_id, s.quantity, s.discount
        FROM fmcg_sales.sales s
        WHERE s.customer_id IS NOT NULL AND s.product_id IS NOT NULL
          AND s.quantity > 0 AND s.discount BETWEEN 0 AND 1 AND s.sales_date IS NOT NULL
    ),
    line_profit AS (
        SELECT sv.customer_id,
            CAST(sv.quantity*ps.unit_price*(1.0-sv.discount) AS FLOAT) AS line_revenue,
            CAST(sv.quantity*ps.unit_cost AS FLOAT) AS cogs,
            CAST(sv.quantity*ps.unit_price*sv.discount AS FLOAT) AS selling_expense,
            CAST(sv.quantity*ps.unit_price*(1.0-sv.discount)*0.08 AS FLOAT) AS logistics_expense
        FROM sales_validated sv
        INNER JOIN product_standardized ps ON sv.product_id = ps.product_id
    ),
    city_kpi AS (
        SELECT ci.city_name,
            SUM(lp.line_revenue) AS city_revenue,
            SUM(lp.line_revenue - lp.cogs - lp.selling_expense - lp.logistics_expense) AS city_profit,
            SUM(lp.line_revenue - lp.cogs - lp.selling_expense - lp.logistics_expense)
                / NULLIF(SUM(lp.line_revenue), 0) AS net_margin_pct
        FROM line_profit lp
        INNER JOIN fmcg_sales.customers c ON lp.customer_id = c.customer_id
        INNER JOIN fmcg_sales.cities ci ON c.city_id = ci.city_id
        GROUP BY ci.city_name
    )
    SELECT TOP 20 city_name, city_revenue, city_profit, net_margin_pct * 100 AS net_margin_pct
    FROM city_kpi ORDER BY city_revenue DESC
  `);

  const cohort = await pool.request().query(`
    WITH sales_validated AS (
        SELECT customer_id, sales_date, transaction_number
        FROM fmcg_sales.sales
        WHERE customer_id IS NOT NULL AND sales_date IS NOT NULL
    ),
    customer_monthly AS (
        SELECT customer_id,
            DATEFROMPARTS(YEAR(sales_date), MONTH(sales_date), 1) AS sales_month,
            COUNT(DISTINCT transaction_number) AS orders
        FROM sales_validated
        GROUP BY customer_id, DATEFROMPARTS(YEAR(sales_date), MONTH(sales_date), 1)
    ),
    first_purchase AS (
        SELECT customer_id, MIN(sales_month) AS cohort_month FROM customer_monthly GROUP BY customer_id
    ),
    cohort_activity AS (
        SELECT fp.cohort_month,
            DATEDIFF(MONTH, fp.cohort_month, cm.sales_month) AS months_since,
            cm.customer_id
        FROM first_purchase fp
        INNER JOIN customer_monthly cm ON fp.customer_id = cm.customer_id
    ),
    cohort_sizes AS (
        SELECT cohort_month, COUNT(*) AS cohort_size FROM first_purchase GROUP BY cohort_month
    ),
    cohort_return AS (
        SELECT cohort_month, months_since, COUNT(DISTINCT customer_id) AS active
        FROM cohort_activity GROUP BY cohort_month, months_since
    )
    SELECT cr.cohort_month, cr.months_since, cs.cohort_size,
           cr.active, cr.active * 100.0 / NULLIF(cs.cohort_size, 0) AS return_rate_pct
    FROM cohort_return cr
    INNER JOIN cohort_sizes cs ON cr.cohort_month = cs.cohort_month
    ORDER BY cr.cohort_month, cr.months_since
  `);

  const bcg = await pool.request().query(`
    WITH ${PRODUCT_CTE},
    monthly_sku AS (
        SELECT sv.product_id, ps.product_name, ps.category_id,
            DATEFROMPARTS(YEAR(sv.sales_date), MONTH(sv.sales_date), 1) AS sales_month,
            SUM(sv.quantity) AS monthly_units,
            SUM(CAST(sv.quantity*ps.unit_price*(1.0-sv.discount)-sv.quantity*ps.unit_cost
                -sv.quantity*ps.unit_price*sv.discount
                -sv.quantity*ps.unit_price*(1.0-sv.discount)*0.08 AS FLOAT)) AS monthly_profit
        FROM fmcg_sales.sales sv
        INNER JOIN product_standardized ps ON sv.product_id = ps.product_id
        WHERE sv.sales_date IS NOT NULL AND sv.quantity > 0 AND sv.discount BETWEEN 0 AND 1
        GROUP BY sv.product_id, ps.product_name, ps.category_id,
                 DATEFROMPARTS(YEAR(sv.sales_date), MONTH(sales_date), 1)
    ),
    sku_totals AS (
        SELECT product_id, product_name, category_id,
            SUM(monthly_units) AS sku_units, SUM(monthly_profit) AS sku_profit
        FROM monthly_sku GROUP BY product_id, product_name, category_id
    ),
    category_avg AS (
        SELECT category_id, AVG(CAST(sku_units AS FLOAT)) AS avg_units
        FROM sku_totals GROUP BY category_id
    ),
    bounds AS (SELECT MIN(sales_month) AS fm, MAX(sales_month) AS lm FROM monthly_sku),
    growth AS (
        SELECT ms.product_id,
            MIN(CASE WHEN ms.sales_month = b.fm THEN ms.monthly_units END) AS first_u,
            MAX(CASE WHEN ms.sales_month = b.lm THEN ms.monthly_units END) AS last_u
        FROM monthly_sku ms CROSS JOIN bounds b GROUP BY ms.product_id
    ),
    bcg_raw AS (
        SELECT st.product_name, st.sku_units, st.sku_profit,
            st.sku_units / NULLIF(ca.avg_units, 0) AS rel_share,
            (g.last_u - g.first_u) / NULLIF(CAST(g.first_u AS FLOAT), 0) * 100 AS growth_pct
        FROM sku_totals st
        INNER JOIN category_avg ca ON st.category_id = ca.category_id
        INNER JOIN growth g ON st.product_id = g.product_id
    ),
    med AS (
        SELECT AVG(rel_share) AS med_share, AVG(growth_pct) AS med_growth FROM bcg_raw
    )
    SELECT b.product_name, b.sku_units, b.sku_profit, b.rel_share, b.growth_pct,
        CASE
            WHEN b.rel_share >= m.med_share AND b.growth_pct >= m.med_growth THEN 'Star'
            WHEN b.rel_share >= m.med_share AND b.growth_pct <  m.med_growth THEN 'Cash Cow'
            WHEN b.rel_share <  m.med_share AND b.growth_pct >= m.med_growth THEN 'Question Mark'
            ELSE 'Dog'
        END AS bcg_quadrant
    FROM bcg_raw b CROSS JOIN med m
  `);

  const bcgCounts = {};
  for (const row of bcg.recordset) {
    bcgCounts[row.bcg_quadrant] = (bcgCounts[row.bcg_quadrant] || 0) + 1;
  }

  const output = {
    exported_at: new Date().toISOString(),
    waterfall: waterfall.recordset[0],
    pareto_summary: paretoSummary.recordset[0],
    pareto_top30: pareto.recordset,
    cities_top20: cities.recordset,
    cohort: cohort.recordset,
    bcg_counts: bcgCounts,
    bcg_skus: bcg.recordset,
  };

  const outPath = path.join(__dirname, '..', 'visuals', 'exploration_data.json');
  fs.writeFileSync(outPath, JSON.stringify(output, null, 2));
  console.log('Exported to', outPath);
  await pool.close();
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
