# FMCG Sales Performance & Commercial Strategy Analytics

> **Status:** Analysis complete — executive summary and visuals published (Jun 2026)

An industry-standard data analytics portfolio demonstrating how FMCG commercial teams can move from raw transaction data to actionable business strategy.

---

## Business Problem

FMCG organizations face persistent pressure on three fronts:

1. **SKU mix** — Which products drive volume vs. margin?
2. **Discount discipline** — Is promotional spend eroding list-price value?
3. **Sales-force productivity** — Which reps deliver the highest commercial ROI?

This project applies a senior analytics lens: every query ties to a management decision, not just a technical exercise.

---

## Business Impact (Target Outcomes)

| Area | Expected Impact |
|------|-----------------|
| Revenue | Identify top revenue SKUs and underperforming categories for assortment reset |
| Margin | Quantify discount leakage and prioritize pricing guardrails |
| Field force | Rank sales rep productivity to inform territory and incentive design |
| Operations | Flag perishable SKUs with slow velocity to reduce waste risk |

---

## Data Source

| Attribute | Value |
|-----------|-------|
| Database | `xomdata_dataset` |
| Schema | `fmcg_sales` |
| Platform | Microsoft SQL Server 2019 |
| Fact table | `fmcg_sales.sales` (~6.76M line items) |
| Catalog | `fmcg_sales.products` (452 SKUs) |

Dimension tables: `categories`, `customers`, `employees`, `cities`, `countries`.

---

## Repository Map

| Path | Purpose |
|------|---------|
| [README.md](README.md) | Project overview and business framing |
| [Strategic_Executive_Summary.md](Strategic_Executive_Summary.md) | Management-ready strategic narrative (completed) |
| [Data_Dictionary.md](Data_Dictionary.md) | Table definitions and KPI formulas |
| [docs/project_log.md](docs/project_log.md) | Daily execution log (task → challenge → lesson) |
| [src/01_data_cleaning.sql](src/01_data_cleaning.sql) | CTE-based cleaning pipeline for `sales` and `products` |
| [src/02_analysis.sql](src/02_analysis.sql) | KPI analysis queries built on cleaned data |
| [src/03_portfolio_deep_dive.sql](src/03_portfolio_deep_dive.sql) | Pareto, regional margin, cohort deep-dive (Template 2) |
| [src/03b_regional_margin_heatmap.sql](src/03b_regional_margin_heatmap.sql) | City-level net margin heatmap (standalone) |
| [src/03c_customer_cohort.sql](src/03c_customer_cohort.sql) | Customer cohort return-rate analysis (standalone) |
| [src/03d_bcg_matrix.sql](src/03d_bcg_matrix.sql) | BCG matrix quadrant inputs for Slide 2 |
| [docs/Dashboard_Storyline.md](docs/Dashboard_Storyline.md) | 3-slide presentation framework (Template 3) |
| [visuals/](visuals/) | Exported charts + `exploration_data.json` |
| [scripts/export_exploration_data.js](scripts/export_exploration_data.js) | Re-run SQL export for charts |
| [scripts/generate_charts.py](scripts/generate_charts.py) | Regenerate PNGs from JSON |

---

## Tech Stack

- **SQL:** T-SQL with CTE-based pipelines
- **Pattern:** Read-only `SELECT` queries (no writes to source database)
- **Visualization:** Chart exports to `/visuals` (Power BI, Excel, or Python — TBD)

---

## How to Run

1. Connect to SQL Server with access to `xomdata_dataset`.
2. Execute `src/01_data_cleaning.sql` to produce the cleaned analytical layer.
3. Execute `src/02_analysis.sql` for KPI outputs.
4. Run `src/03_portfolio_deep_dive.sql` (and `03b` / `03c`) for strategic deep-dives.
5. Build slides using [docs/Dashboard_Storyline.md](docs/Dashboard_Storyline.md).
6. Document daily progress in `docs/project_log.md`.

---

## Author

Portfolio project — FMCG Data Analytics Lead perspective.
