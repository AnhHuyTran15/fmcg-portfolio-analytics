# Dashboard Storyline — Product Portfolio Health (Template 3)

> **Audience:** Commercial Director, Category Management, CFO  
> **Data foundation:** [src/03_portfolio_deep_dive.sql](../src/03_portfolio_deep_dive.sql), [03b_regional_margin_heatmap.sql](../src/03b_regional_margin_heatmap.sql), [03c_customer_cohort.sql](../src/03c_customer_cohort.sql)  
> **Assumed fields:** `unit_cost`, `selling_expense`, `logistics_expense` (see [Data_Dictionary.md](../Data_Dictionary.md#assumed-cost-fields-for-profit-analysis))

---

## Presentation Introduction (use when opening to your boss)

Over the past five months, our FMCG portfolio generated revenue across 452 SKUs and 96 cities — but revenue alone does not tell us where we are making or losing money. This analysis applies industry-standard cost assumptions to reconstruct profit at the SKU, city, and customer level, because our source system records list price but not COGS or logistics. The findings point to three operating decisions: stop funding burden SKUs that tie up inventory without profit, fix cities where high sales volume masks thin margins from discounting and delivery cost, and shift marketing spend toward customer cohorts that actually return after their first purchase. The following three slides translate data into action — where profit leaks, where to focus, and what to cut, keep, or re-price.

---

## Slide 1 — The Profitability Leak

### Strategic message

A minority of SKUs drive the majority of profit; the long tail and "burden" SKUs erode operating efficiency through slow velocity, inventory holding cost, and promotional spend without return.

### What the data shows

| Leak source | SQL signal | Operating-cost interpretation |
|-------------|------------|-------------------------------|
| Discount leakage | High `selling_expense` (discount_amount) | Promo spend reduces net margin before logistics |
| COGS drag | High `unit_cost` on Low-class SKUs | Commodity SKUs need volume to cover fixed ops cost |
| Logistics drag | `logistics_expense` = 8% of revenue | Last-mile cost-to-serve varies by city order density |
| Inventory burden | `burden_flag = 'Burden SKU'` | Low revenue + slow velocity = working capital trap |

### Recommended chart: **Waterfall Chart**

**Structure (left → right):**

1. **Gross Revenue** — `SUM(line_revenue)` across portfolio  
2. **− COGS** — `SUM(quantity × unit_cost)`  
3. **= Gross Profit**  
4. **− Selling Expense** — `SUM(discount_amount)`  
5. **− Logistics Expense** — `SUM(line_revenue × 8%)`  
6. **= Net Operating Profit**  

**Why waterfall:** Executives see *where* profit is consumed step-by-step — not just the endpoint. It directly supports a conversation about cutting promo spend vs. renegotiating COGS vs. consolidating delivery routes.

**Supporting chart:** Horizontal bar — Top 20 SKUs by `sku_profit` with `cumulative_profit_pct` line overlay (Pareto curve from Analysis 1).

**Query source:** `03_portfolio_deep_dive.sql` → Analysis 1 (`sku_pareto`, `burden_flag`).

---

## Slide 2 — Strategic Focus (BCG Matrix)

### Strategic message

Not all SKUs deserve equal investment. The BCG matrix separates **Stars** (invest), **Cash Cows** (harvest), **Question Marks** (test or kill), and **Dogs** (rationalize).

### Variables needed from current dataset

| BCG axis | Variable | Source column / derivation |
|----------|----------|----------------------------|
| **X-axis: Relative Market Share** (proxy) | SKU unit volume vs. category average | `sku_units / AVG(sku_units) OVER (PARTITION BY category_id)` from Analysis 1 |
| **Y-axis: Market Growth Rate** (proxy) | Month-over-month unit growth by SKU | `Δ sku_units` by `sales_month` (Jan–May 2018 window) |
| **Bubble size: Profit** | Absolute profit contribution | `sku_profit` from Analysis 1 |
| **Color: Category** | Portfolio segment | `category_id` → `categories.category_name` |

### BCG quadrant rules (applied to proxies)

| Quadrant | Condition | Action |
|----------|-----------|--------|
| **Star** | Above-median growth + above-median share | Invest marketing & shelf space |
| **Cash Cow** | Below-median growth + above-median share | Harvest margin; protect distribution |
| **Question Mark** | Above-median growth + below-median share | Test with targeted promo; set 90-day kill criteria |
| **Dog** | Below-median growth + below-median share | Rationalize — delist or bundle |

### Recommended chart: **Bubble Scatter Plot**

- **X-axis:** Relative unit share (volume index vs. category mean)  
- **Y-axis:** Unit growth rate (% MoM or vs. prior 3-month avg)  
- **Bubble size:** `sku_profit`  
- **Quadrant lines:** Median X and median Y  
- **Labels:** Top 15 SKUs by profit only (avoid clutter)

**Why scatter:** One visual maps growth potential, competitive position, and profit weight — the standard language of portfolio strategy reviews.

**Data gap note:** True BCG uses market share vs. competitors; we proxy with *share within our own category sales*. Document this assumption when presenting.

---

## Slide 3 — Action Plan — SKU Rationalization

### Strategic message

Operating cost optimization requires three parallel workstreams: **invest** in proven winners, **cut** burden SKUs, and **re-price** cities/SKUs where margin leaks.

### SKU / team action matrix

| Action | Criteria (from SQL) | Teams to engage | Chart support |
|--------|---------------------|-----------------|---------------|
| **Continue marketing** | `pareto_tier = 'Vital Few'` AND `burden_flag = 'Core / Growth SKU'` AND BCG Star or Cash Cow | Brand marketing, trade marketing, key account | Pareto bar + BCG Stars quadrant highlight |
| **Immediate cuts** | `burden_flag = 'Burden SKU'` OR BCG Dog AND `sku_operating_cost > sku_profit` | Supply chain (delist), finance (write-off slow inventory) | Scatter: Volume (X) vs. Margin % (Y) — bottom-left quadrant |
| **Price review** | City `heatmap_segment = 'High Revenue / Low Margin'` OR SKU `sku_discount_rate > category median` | Pricing, revenue management, logistics | Regional heatmap (city × net_margin_pct) + discount rate by SKU bar |

### Recommended chart for rationalization argument

**Primary: Scatter plot**

- **X-axis:** Volume (`sku_units` or `sales_velocity`)  
- **Y-axis:** Margin % (`sku_profit / sku_revenue`)  
- **Color:** `burden_flag` or BCG quadrant  
- **Annotation zones:**  
  - Top-right = **Invest** (high volume, high margin)  
  - Top-left = **Re-price or reduce discount** (low volume, high margin — niche premium)  
  - Bottom-right = **Cut or bundle** (high volume, low margin — promo trap)  
  - Bottom-left = **Delist first** (burden SKUs)

**Secondary: Heatmap table** — 96 cities × `net_margin_pct` (from Analysis 2) to prioritize geographic pricing workshops.

### Cohort overlay (retention lens)

Before cutting acquisition spend globally, check Analysis 3: if recent cohorts show `return_rate_pct < 15%` in month +1, the problem is **product-market fit or promo quality**, not SKU mix alone. Coordinate with CRM before delisting SKUs popular in first-purchase baskets.

---

## Assumed Cost Fields (for profit analysis)

Documented for transparency when presenting to leadership:

| Field | Formula | FMCG rationale |
|-------|---------|----------------|
| `unit_cost` | `unit_price × 0.68` (Low), `× 0.62` (Medium), `× 0.52` (High) | Typical gross-margin tiers by product class |
| `selling_expense` | `discount_amount` | Promotional spend is direct margin leakage |
| `logistics_expense` | `line_revenue × 8%` | Industry last-mile benchmark for FMCG distribution |
| `line_profit` | `line_revenue − cogs − selling_expense − logistics_expense` | Net operating profit proxy per transaction line |

---

## Suggested slide order for a 10-minute briefing

1. **Title + Introduction paragraph** (above)  
2. **Slide 1:** Waterfall — where profit leaks  
3. **Slide 2:** BCG scatter — where to focus investment  
4. **Slide 3:** Rationalization matrix — cut / keep / re-price  
5. **Appendix:** Cohort return rates (Analysis 3) + data assumptions table  

---

## Export checklist for `/visuals`

| File name | Chart type | SQL source |
|-----------|------------|------------|
| `waterfall_profit_bridge.png` | Waterfall | Aggregated totals from `03_portfolio_deep_dive.sql` |
| `pareto_sku_profit.png` | Bar + cumulative line | Analysis 1 |
| `bcg_matrix_skus.png` | Bubble scatter | Analysis 1 + monthly growth CTE |
| `regional_margin_heatmap.png` | Heatmap / conditional table | `03b_regional_margin_heatmap.sql` |
| `sku_rationalization_scatter.png` | Volume vs. margin scatter | Analysis 1 |
| `cohort_return_curves.png` | Line chart by cohort month | `03c_customer_cohort.sql` |
