# Data Dictionary — FMCG Sales Analytics

> **Schema:** `fmcg_sales` | **Database:** `xomdata_dataset`

This document defines source tables, derived fields from the cleaning layer, and senior-level KPIs used in commercial reporting.

---

## Source Tables

### `fmcg_sales.sales` (Fact — line item grain)

One row per product line within a transaction.

| Column | Type | Nullable | Description |
|--------|------|----------|-------------|
| `sales_id` | int | NO | Surrogate primary key |
| `salesperson_id` | int | YES | FK to `employees.employee_id` |
| `customer_id` | int | YES | FK to `customers.customer_id` |
| `product_id` | int | YES | FK to `products.product_id` |
| `quantity` | int | YES | Units sold on this line |
| `discount` | decimal(10,2) | YES | Discount as a fraction (e.g. `0.2` = 20% off) |
| `total_price` | decimal(12,2) | YES | Recorded line total — **often 0; do not use without validation** |
| `sales_date` | datetime2 | YES | Transaction timestamp (~1% NULL) |
| `transaction_number` | nvarchar(25) | YES | Basket / order identifier |

**Grain:** `sales_id` (one line item per row)

---

### `fmcg_sales.products` (Dimension — SKU grain)

| Column | Type | Nullable | Description |
|--------|------|----------|-------------|
| `product_id` | int | NO | SKU identifier |
| `product_name` | nvarchar(45) | NO | Product display name |
| `price` | decimal(12,4) | YES | Catalog unit price (list price proxy) |
| `category_id` | int | YES | FK to `categories.category_id` |
| `product_class` | nvarchar(15) | YES | Commercial class: Low / Medium / High |
| `modify_date` | datetime2 | YES | Last catalog update |
| `resistant` | nvarchar(15) | YES | Durability attribute; may contain `Unknown` |
| `is_allergic` | nvarchar(20) | YES | Allergen flag; may contain `Unknown` |
| `vitality_days` | int | YES | Shelf-life indicator (days); relevant for perishables |

**Grain:** `product_id`

---

### `fmcg_sales.categories`

| Column | Type | Description |
|--------|------|-------------|
| `category_id` | int | Category PK |
| `category_name` | nvarchar(45) | Category label |

---

### `fmcg_sales.customers`

| Column | Type | Description |
|--------|------|-------------|
| `customer_id` | int | Customer PK |
| `first_name`, `middle_initial`, `last_name` | nvarchar | Customer name |
| `city_id` | int | FK to `cities.city_id` |
| `address` | nvarchar(90) | Street address |

---

### `fmcg_sales.employees`

| Column | Type | Description |
|--------|------|-------------|
| `employee_id` | int | Employee PK (join key for `sales.salesperson_id`) |
| `first_name`, `middle_initial`, `last_name` | nvarchar | Rep name |
| `birth_date` | date | Date of birth |
| `gender` | nvarchar(10) | Gender |
| `city_id` | int | FK to `cities.city_id` |
| `hire_date` | datetime2 | Tenure anchor for rep ROI |

---

### `fmcg_sales.cities` / `fmcg_sales.countries`

Geographic hierarchy: `customers.city_id` → `cities.country_id` → `countries`.

---

## Derived Fields (Cleaning Layer)

Produced by [src/01_data_cleaning.sql](src/01_data_cleaning.sql):

| Field | Formula / Logic | Purpose |
|-------|-----------------|---------|
| `unit_price` | `products.price` | Catalog list price per unit |
| `gross_list_value` | `quantity * unit_price` | Pre-discount line value |
| `discount_amount` | `gross_list_value * discount` | Absolute discount given |
| `line_revenue` | `gross_list_value * (1 - discount)` | Net line revenue (derived) |
| `revenue_source` | `'DERIVED_FROM_CATALOG'` or `'RAW_TOTAL_PRICE'` | Audit trail for revenue calculation |
| `is_missing_sales_date` | `1` if `sales_date IS NULL` | Exclude from time-series KPIs |
| `is_allergic_clean` | `NULL` if source was `Unknown` | Clean segmentation for compliance |
| `resistant_clean` | `NULL` if source was `Unknown` | Clean segmentation for durability |

---

## KPI Definitions

### Gross Revenue

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(line_revenue)` |
| **Grain** | Any slice (total, category, SKU, rep, period) |
| **Business use** | Top-line commercial performance tracking |

---

### Net Revenue

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(line_revenue)` where `discount` is within valid bounds (0–1) |
| **Grain** | Same as Gross Revenue |
| **Business use** | Realized sales after promotional deductions |
| **Note** | In this dataset, Net Revenue equals derived line revenue after discount validation |

---

### Gross Margin %

| Attribute | Value |
|-----------|-------|
| **Formula** | `(revenue - estimated_cogs) / revenue` |
| **Grain** | SKU, category, or total |
| **Business use** | Pricing and promotion profitability decisions |
| **Caveat** | COGS is not in source data. Use `price` as a *list price proxy* only. Document as estimated until cost data is integrated |

---

### Units Sold

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(quantity)` |
| **Grain** | SKU, category, rep, period |
| **Business use** | Volume tracking and supply planning |

---

### Sales Velocity

| Attribute | Value |
|-----------|-------|
| **Formula** | `units_sold / COUNT(DISTINCT selling_days)` per SKU |
| **Grain** | `product_id` (exclude rows where `is_missing_sales_date = 1`) |
| **Business use** | Shelf replenishment, listing decisions, perishable risk management |

---

### Discount Rate

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(discount_amount) / SUM(gross_list_value)` |
| **Grain** | SKU, category, rep, or total |
| **Business use** | Promo discipline — identifies discount leakage |

---

### SKU Performance Score

| Attribute | Value |
|-----------|-------|
| **Formula** | Composite ranking: revenue percentile + unit percentile + margin contribution percentile |
| **Grain** | `product_id` |
| **Business use** | Assortment optimization — invest in winners, delist tail |

---

### Sales Rep ROI

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(line_revenue) / DATEDIFF(month, hire_date, MAX(sales_date))` per rep |
| **Grain** | `salesperson_id` |
| **Business use** | Field force investment, territory design, incentive calibration |
| **Caveat** | Tenure denominator should exclude reps with `hire_date` after first sale |

---

### Category Mix %

| Attribute | Value |
|-----------|-------|
| **Formula** | `category_revenue / total_revenue` |
| **Grain** | `category_id` |
| **Business use** | Portfolio balance — detect over-reliance on single categories |

---

### Average Order Value (AOV)

| Attribute | Value |
|-----------|-------|
| **Formula** | `SUM(line_revenue) / COUNT(DISTINCT transaction_number)` |
| **Grain** | Total or by period / segment |
| **Business use** | Basket economics and cross-sell effectiveness |

---

### Perishables Risk Index

| Attribute | Value |
|-----------|-------|
| **Formula** | Flag SKUs where `vitality_days` &lt; threshold AND sales velocity &lt; category median |
| **Grain** | `product_id` |
| **Business use** | Waste reduction — slow movers on short shelf-life products |

---

## Data Quality Flags

| Flag | Condition | Recommended handling |
|------|-----------|---------------------|
| `is_missing_sales_date` | `sales_date IS NULL` | Exclude from time-series; include in static totals with disclosure |
| `revenue_source = DERIVED_FROM_CATALOG` | `total_price = 0` or unreliable | Use `line_revenue` for all P&L metrics |
| `is_allergic_clean IS NULL` | Source was `Unknown` | Exclude from allergen compliance reports |
| Orphan `product_id` | No match in `products` | Exclude from analysis; log for data steward |

---

## Assumed Cost Fields (for Profit Analysis)

Source data lacks COGS, shipping, and selling expense columns. The deep-dive layer ([src/03_portfolio_deep_dive.sql](src/03_portfolio_deep_dive.sql)) applies FMCG industry benchmarks:

| Field | Formula | Rationale |
|-------|---------|-----------|
| `unit_cost` | `unit_price × 0.68` (Low), `× 0.62` (Medium), `× 0.52` (High) | Gross-margin tiers by `product_class` |
| `selling_expense` | `discount_amount` | Promotional discount = direct margin leakage |
| `logistics_expense` | `line_revenue × 0.08` | 8% last-mile benchmark for FMCG distribution |
| `line_profit` | `line_revenue − cogs − selling_expense − logistics_expense` | Net operating profit proxy per line item |
| `burden_flag` | Low revenue (≤ P25) AND slow velocity (< median) | Inventory/working-capital drag |
| `heatmap_segment` | High revenue + low margin vs. city benchmarks | Cost-to-serve problem cities |
| `return_rate_pct` | Cohort active customers / cohort size by month offset | Customer acquisition ROI |
