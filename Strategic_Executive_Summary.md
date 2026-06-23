# Strategic Executive Summary

> **Audience:** C-suite, Commercial Director, Category Management  
> **Status:** Complete — based on live analysis (Jan–May 2018, `fmcg_sales` schema)  
> **Supporting visuals:** [visuals/](visuals/) | **Data export:** [visuals/exploration_data.json](visuals/exploration_data.json)

---

## Situation

Our FMCG portfolio operates across **452 SKUs**, **96 cities**, and **~6.75M transaction lines** in the Jan–May 2018 window. Gross revenue reached **$4.29 billion** in the period, distributed across food, beverage, and specialty grocery categories (e.g., produce, seafood, dry goods, frozen).

Geographically, revenue is **highly dispersed** — the top 10 cities each contribute ~$46–48M, with no single city dominating more than ~1.1% of total revenue. This is a **national footprint with local execution risk**: small margin differences at city level compound across scale.

The portfolio is **actively sold** — discounting is present but controlled at **~3.1% of gross list value** ($132M in promotional leakage). The larger structural cost is **COGS at 62.5% of revenue** ($2.68B), consistent with commodity-heavy FMCG mix.

---

## Complication

Three profit leaks emerged from the deep-dive analysis:

### 1. Portfolio concentration is real — but not extreme 80/20

**242 SKUs (53% of the catalog)** generate **80% of net profit** — not 20% of SKUs as classic Pareto would suggest. The remaining **210 SKUs** still matter for assortment breadth, but **121 SKUs classify as BCG "Dogs"** (low share, low growth) and are prime rationalization candidates.

Top profit drivers include *Puree - Passion Fruit*, *Shrimp - 31/40*, and *Tia Maria* — each contributing ~$6.5M in estimated net profit.

### 2. Logistics is the silent margin eroder — not discounting

After COGS, the **largest controllable leak is logistics** at **$343M (8% of revenue)** under our last-mile benchmark. Selling expense (discounts) is only **$132M**. Leadership attention often focuses on promotions; the data says **cost-to-serve and COGS structure** deserve equal scrutiny.

**Net operating margin: 26.4%** ($1.13B net profit on $4.29B revenue).

### 3. Regional margins are uniformly thin — no "star cities," many look-alikes

Top cities by revenue (Tucson, Jackson, Sacramento) all sit at **~26.3–26.5% net margin** — a **tight 20bps band**. There are no obvious "high revenue / catastrophic margin" outliers in the top 20, which suggests margin pressure is **systemic** (COGS + logistics model) rather than isolated to a few bad markets. Route consolidation and regional pricing still matter, but the lever is **portfolio-wide cost structure**, not fixing one city.

### 4. Customer retention is exceptionally strong — for the Jan 2018 cohort

The January acquisition cohort (**98,759 customers**) shows **100% month-1–3 return rates** and **99.1% at month 4**. This indicates either high habitual purchase frequency in the dataset or that later-month acquisitions need separate tracking. **Do not cut acquisition spend globally** without segmenting newer cohorts (Feb–May).

---

## Resolution

| Priority | Action | Data basis |
|----------|--------|------------|
| **1. SKU rationalization** | Delist or bundle **121 Dog SKUs**; protect **114 Stars** and **117 Cash Cows** | BCG matrix ([bcg_matrix_skus.png](visuals/bcg_matrix_skus.png)) |
| **2. COGS renegotiation** | Target **Low/Medium class** suppliers — 62.5% COGS ratio leaves only 37.5% gross profit before logistics | Waterfall ([waterfall_profit_bridge.png](visuals/waterfall_profit_bridge.png)) |
| **3. Logistics optimization** | $343M logistics proxy — consolidate low-density city routes, renegotiate 3PL | Regional margin analysis |
| **4. Promo discipline (selective)** | Discount rate is 3.1% — tighten on **Dog** and **Question Mark** SKUs only | Pareto + BCG scatter |
| **5. Invest in winners** | Top 30 SKUs = ~15% cumulative profit — ensure availability and shelf priority | Pareto ([pareto_sku_profit.png](visuals/pareto_sku_profit.png)) |

---

## Expected Business Impact

| Metric | Current (Jan–May 2018) | Target (12-month) | Rationale |
|--------|------------------------|-------------------|-----------|
| **Gross Revenue** | $4.29B | $4.5B (+5%) | Focus investment on Stars/Cash Cows |
| **Net Operating Margin** | 26.4% | 28.5% (+210 bps) | Dog delisting + 1% logistics savings |
| **Discount Rate** | 3.1% | 2.5% | Promo guardrails on tail SKUs |
| **SKUs driving 80% profit** | 242 (53%) | 200 (44%) | Catalog rationalization |
| **Logistics as % of revenue** | 8.0% | 7.0% | Route consolidation in bottom-50 cities |

**Estimated annualized upside:** If logistics drops 1 point ($43M on current run-rate) and 50 Dog SKUs are delisted with no revenue loss on retained customers (substitution to Stars), **net profit could improve by $50–75M** (~4–7% uplift on $1.13B base).

*All profit figures use assumed COGS tiers by `product_class` and 8% logistics proxy — see [Data_Dictionary.md](Data_Dictionary.md#assumed-cost-fields-for-profit-analysis).*

---

## Recommendations

1. **Approve SKU rationalization of 121 Dog SKUs** — begin with bottom quartile by profit per unit ([sku_rationalization_scatter.png](visuals/sku_rationalization_scatter.png)); 90-day substitution test before permanent delist.

2. **Launch COGS review on Low-class products** — 32% assumed gross margin is thin; renegotiate or reformulate top 20 Low-class SKUs by volume.

3. **Commission logistics network study** — $343M estimated cost-to-serve; target 1% savings ($43M) via route density analysis in cities below median revenue.

4. **Protect the Vital Few** — Top 20 SKUs by profit; assign dedicated supply chain SLA and prevent out-of-stock.

5. **Segment CRM by cohort month** — Jan cohort retention is near-perfect; build separate KPIs for Feb–May acquisitions before reducing acquisition spend.

---

## Presentation Introduction

Over the past five months, our FMCG portfolio generated **$4.29 billion in revenue** across 452 SKUs and 96 cities — but revenue alone does not reveal where we earn or leak money. By reconstructing profit using industry-standard COGS and logistics assumptions, we identified **$1.13 billion in net operating profit at 26.4% margin**, with COGS consuming 62.5% and logistics another 8%. **242 SKUs drive 80% of profit**, while **121 SKUs sit in the "Dog" quadrant** with low share and low growth. Discounting is only 3.1% of list value — our bigger opportunities are **catalog rationalization, COGS negotiation, and logistics consolidation** — not blanket promo cuts. This briefing presents three decisions: where profit leaks, where to invest, and what to cut.

---

## Appendix

| Asset | Link |
|-------|------|
| KPI definitions | [Data_Dictionary.md](Data_Dictionary.md) |
| Cleaning SQL | [src/01_data_cleaning.sql](src/01_data_cleaning.sql) |
| Deep-dive SQL | [src/03_portfolio_deep_dive.sql](src/03_portfolio_deep_dive.sql) |
| Dashboard storyline | [docs/Dashboard_Storyline.md](docs/Dashboard_Storyline.md) |
| Charts | [visuals/waterfall_profit_bridge.png](visuals/waterfall_profit_bridge.png), [visuals/bcg_matrix_skus.png](visuals/bcg_matrix_skus.png), [visuals/pareto_sku_profit.png](visuals/pareto_sku_profit.png), [visuals/cohort_return_curves.png](visuals/cohort_return_curves.png), [visuals/regional_margin_heatmap.png](visuals/regional_margin_heatmap.png) |
| Execution log | [docs/project_log.md](docs/project_log.md) |
