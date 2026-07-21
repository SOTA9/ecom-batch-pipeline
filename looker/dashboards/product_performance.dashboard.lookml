- dashboard: product_performance
  title: "Product Performance"
  layout: newspaper
  preferred_viewer: dashboards-next
  description: "Merchandising view: which products to push, discount, or discontinue — units sold, revenue, gross margin %, and customer rating per product per month."

  filters:
  - name: month_filter
    title: "Sales Month"
    type: field_filter
    default_value: "12 months"
    model: ecommerce
    explore: mart_product_performance
    field: mart_product_performance.sales_month

  - name: category_filter
    title: "Category"
    type: field_filter
    default_value: ""
    model: ecommerce
    explore: mart_product_performance
    field: mart_product_performance.category_name

  elements:
  - title: "Top 15 Products by Revenue"
    name: top_products_revenue
    model: ecommerce
    explore: mart_product_performance
    type: looker_bar
    fields: [mart_product_performance.product_name, mart_product_performance.revenue_usd]
    sorts: [mart_product_performance.revenue_usd desc]
    limit: 15
    listen:
      month_filter: mart_product_performance.sales_month
      category_filter: mart_product_performance.category_name
    row: 0
    col: 0
    width: 8
    height: 6

  - title: "Avg Gross Margin %"
    name: avg_gross_margin_pct
    model: ecommerce
    explore: mart_product_performance
    type: single_value
    fields: [mart_product_performance.gross_margin_pct]
    listen:
      month_filter: mart_product_performance.sales_month
      category_filter: mart_product_performance.category_name
    row: 0
    col: 8
    width: 4
    height: 3

  - title: "Avg Customer Rating"
    name: avg_customer_rating
    model: ecommerce
    explore: mart_product_performance
    type: single_value
    fields: [mart_product_performance.avg_rating]
    listen:
      month_filter: mart_product_performance.sales_month
      category_filter: mart_product_performance.category_name
    row: 3
    col: 8
    width: 4
    height: 3

  - title: "Revenue vs Margin % — Bottom 15 Products (Discount/Discontinue Candidates)"
    name: low_margin_products
    model: ecommerce
    explore: mart_product_performance
    type: table
    fields: [
      mart_product_performance.product_name,
      mart_product_performance.units_sold,
      mart_product_performance.revenue_usd,
      mart_product_performance.gross_margin_pct,
      mart_product_performance.avg_rating
    ]
    sorts: [mart_product_performance.gross_margin_pct asc]
    limit: 15
    listen:
      month_filter: mart_product_performance.sales_month
      category_filter: mart_product_performance.category_name
    row: 6
    col: 0
    width: 12
    height: 6
