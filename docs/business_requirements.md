# Business Requirements → Data Products Traceability

This template isn't just a technical exercise in Bronze/Silver/Gold — every
table exists because it answers a specific business question. Use this
document as the pattern when replicating on a new client engagement:
start from the business questions the stakeholder actually asks, then work
backward to the mart, then the fact/dim, then the source.

## Traceability matrix

| Business question | Owner | KPI(s) | Data product | Refresh |
|---|---|---|---|---|
| "What was revenue yesterday/this week/this month, by category and country?" | Finance / Exec | Net revenue, GMV, AOV, cancellation rate | `mart_daily_revenue` → Looker **Revenue Overview** dashboard | Daily, 03:00 UTC |
| "Which products should we push, discount, or discontinue?" | Merchandising | Units sold, gross margin %, avg. customer rating | `mart_product_performance` → Looker **Product Performance** dashboard | Daily, 03:00 UTC |
| "How well do we retain customers after acquisition?" | Growth / CRM | Cohort retention curve, revenue per cohort-month | `mart_customer_cohorts` | Daily, 03:00 UTC |
| "Which customers are most valuable, and which valuable customers are at risk of churning?" | Growth / CRM (retention & win-back campaigns) | RFM segment, lifetime revenue, recency | `mart_customer_ltv` → Looker **Customer LTV & RFM Segments** dashboard | Daily, 03:00 UTC |
| "Which products should we bundle or cross-sell?" | Merchandising | Co-occurrence, support, confidence | `mart_basket_affinity` → **Product Affinity** explore (analyst tool, no fixed dashboard) | Daily, 03:00 UTC |
| "Which regions/countries are growing or declining?" | Regional Ops / Marketing | Revenue, order count, AOV by country/region | `mart_geo_performance` → **Regional Performance** explore | Daily, 03:00 UTC |
| "Was this customer a Gold-tier member when they placed this order?" (point-in-time attribute lookup) | Finance / Support | Historical tier/segment at order time | `dim_customer` (SCD2) joined to `fct_orders` | Daily, 03:00 UTC |
| "What was this product's price/category when this order was placed?" | Finance (revenue restatement) | Historical price/category at order time | `dim_product` (SCD2) joined to `fct_orders` | Daily, 03:00 UTC |
| "Is today's data trustworthy before I present it?" | Data Engineering / BI | Orphan FK %, revenue reconciliation, row-count reconciliation | `analytics_ecommerce.data_quality_log` → monitoring dashboard | After every Gold run |
| "Is the pipeline on schedule?" | Data Engineering | Watermark staleness, DAG SLA | `pipeline_watermarks` + Airflow SLA alerts | Continuous |

## How to extend this pattern on a new engagement

1. **Interview stakeholders first, model second.** Write down the literal
   business questions before opening a SQL editor. Each question becomes a
   row in a table like the one above.
2. **One KPI, one owner, one mart.** If Finance and Merchandising both ask
   for "top products" but mean different things (revenue vs. margin vs.
   volume), that's a signal you need two marts, or one mart with enough
   dimensions to serve both without ambiguity — resolve this explicitly,
   don't let two teams silently disagree using two different queries.
3. **Only add SCD Type 2 where a point-in-time business question exists**
   (see `docs/architecture.md` §4). If nobody asks "what was X's value
   when Y happened," it's Type 1, full stop — don't pre-build history
   nobody asked for.
4. **Every mart ships with at least a Looker explore**, not just a table. A
   mart with no corresponding Looker object is unfinished — stakeholders
   evaluate it in Looker, not the SQL. A fixed dashboard is required when a
   stakeholder needs a recurring, no-questions-asked view (e.g. Finance
   checking revenue every morning). A bare explore is sufficient when the
   consumer is an analyst doing ad hoc investigation (e.g.
   `mart_basket_affinity` — merchandising pulls different cuts of
   cross-sell data for different bundle decisions, not the same fixed view
   daily). Don't build a dashboard nobody asked for any more than you'd
   build a mart nobody asked for.
5. **Every dashboard's primary KPI gets a DQ reconciliation check** in
   `monitoring/reconciliation.py` before go-live — if Finance is going to
   present `net_revenue_usd` in a board meeting, that number needs an
   automated cross-check against its Silver source, not just a dbt
   `not_null` test.

## KPI definitions (single source of truth — do not redefine elsewhere)

- **Net revenue** = gross order value minus cancelled-order value.
  Defined once in `mart_daily_revenue.net_revenue_usd` and in LookML
  `mart_daily_revenue.view.lkml`; never recompute inline in a dashboard tile.
- **Gross margin %** = (revenue − cost of goods) / revenue. Defined in
  `mart_product_performance.gross_margin_pct`.
- **AOV** = net revenue / order count, computed as a LookML ratio measure
  (never pre-aggregated as an average-of-averages, which is mathematically
  wrong across grouped dimensions).
- **Cohort retention** = active customers in month N since acquisition
  month / customers acquired in that cohort month — see
  `mart_customer_cohorts`.

