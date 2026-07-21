- dashboard: revenue_overview
  title: "Revenue Overview"
  layout: newspaper
  preferred_viewer: dashboards-next
  description: "Daily/weekly/monthly GMV, net revenue, AOV, revenue by category and country. Backed by mart_daily_revenue for sub-second loads."

  filters:
  - name: date_filter
    title: "Order Date"
    type: field_filter
    default_value: "90 days"
    model: ecommerce
    explore: mart_daily_revenue
    field: mart_daily_revenue.order_date

  elements:
  - title: "Net Revenue Trend"
    name: net_revenue_trend
    model: ecommerce
    explore: mart_daily_revenue
    type: looker_line
    fields: [mart_daily_revenue.order_date, mart_daily_revenue.net_revenue_usd]
    listen:
      date_filter: mart_daily_revenue.order_date
    row: 0
    col: 0
    width: 12
    height: 6

  - title: "Revenue by Category"
    name: revenue_by_category
    model: ecommerce
    explore: mart_daily_revenue
    type: looker_bar
    fields: [mart_daily_revenue.category_name, mart_daily_revenue.net_revenue_usd]
    sorts: [mart_daily_revenue.net_revenue_usd desc]
    limit: 15
    listen:
      date_filter: mart_daily_revenue.order_date
    row: 6
    col: 0
    width: 6
    height: 6

  - title: "Revenue by Country"
    name: revenue_by_country
    model: ecommerce
    explore: mart_daily_revenue
    type: looker_map
    fields: [mart_daily_revenue.country_code, mart_daily_revenue.net_revenue_usd]
    listen:
      date_filter: mart_daily_revenue.order_date
    row: 6
    col: 6
    width: 6
    height: 6

  - title: "AOV"
    name: aov_single_value
    model: ecommerce
    explore: mart_daily_revenue
    type: single_value
    fields: [mart_daily_revenue.avg_order_value_usd]
    listen:
      date_filter: mart_daily_revenue.order_date
    row: 12
    col: 0
    width: 4
    height: 4

  - title: "Cancellation Rate"
    name: cancellation_rate_single_value
    model: ecommerce
    explore: fct_orders
    type: single_value
    fields: [fct_orders.cancellation_rate]
    listen:
      date_filter: mart_daily_revenue.order_date
    row: 12
    col: 4
    width: 4
    height: 4
