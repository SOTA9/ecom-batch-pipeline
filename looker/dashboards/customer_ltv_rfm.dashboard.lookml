- dashboard: customer_ltv_rfm
  title: "Customer LTV & RFM Segments"
  layout: newspaper
  preferred_viewer: dashboards-next
  description: "Growth/CRM view: who are our most valuable customers, and which valuable customers are at risk of churning — for retention and win-back targeting."

  filters:
  - name: segment_filter
    title: "RFM Segment"
    type: field_filter
    default_value: ""
    model: ecommerce
    explore: mart_customer_ltv
    field: mart_customer_ltv.rfm_segment

  - name: tier_filter
    title: "Customer Tier"
    type: field_filter
    default_value: ""
    model: ecommerce
    explore: mart_customer_ltv
    field: mart_customer_ltv.tier

  elements:
  - title: "Customers by RFM Segment"
    name: customers_by_segment
    model: ecommerce
    explore: mart_customer_ltv
    type: looker_bar
    fields: [mart_customer_ltv.rfm_segment, mart_customer_ltv.customer_count]
    sorts: [mart_customer_ltv.customer_count desc]
    listen:
      segment_filter: mart_customer_ltv.rfm_segment
      tier_filter: mart_customer_ltv.tier
    row: 0
    col: 0
    width: 6
    height: 6

  - title: "Total Lifetime Revenue at Risk (\u201cAt Risk\u201d segment)"
    name: revenue_at_risk
    model: ecommerce
    explore: mart_customer_ltv
    type: single_value
    fields: [mart_customer_ltv.total_lifetime_revenue_usd]
    filters:
      mart_customer_ltv.rfm_segment: "At Risk"
    row: 0
    col: 6
    width: 3
    height: 3

  - title: "Avg Recency (days since last order)"
    name: avg_recency
    model: ecommerce
    explore: mart_customer_ltv
    type: single_value
    fields: [mart_customer_ltv.avg_recency_days]
    listen:
      segment_filter: mart_customer_ltv.rfm_segment
      tier_filter: mart_customer_ltv.tier
    row: 3
    col: 6
    width: 3
    height: 3

  - title: "Champions and At-Risk Customers — Highest Lifetime Value First"
    name: top_customers_by_segment
    model: ecommerce
    explore: mart_customer_ltv
    type: table
    fields: [
      mart_customer_ltv.customer_key,
      mart_customer_ltv.rfm_segment,
      mart_customer_ltv.tier,
      mart_customer_ltv.total_lifetime_revenue_usd,
      mart_customer_ltv.recency_days,
      mart_customer_ltv.avg_lifetime_orders
    ]
    filters:
      mart_customer_ltv.rfm_segment: "Champions, At Risk"
    sorts: [mart_customer_ltv.total_lifetime_revenue_usd desc]
    limit: 25
    row: 6
    col: 0
    width: 12
    height: 6