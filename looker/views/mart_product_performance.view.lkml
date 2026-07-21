view: mart_product_performance {
  sql_table_name: `marts_ecommerce.mart_product_performance` ;;

  dimension: product_id {
    type: number
    sql: ${TABLE}.product_id ;;
  }

  dimension: sales_month {
    type: date_month
    sql: ${TABLE}.sales_month ;;
  }

  dimension: category_name {
    type: string
    sql: ${TABLE}.category_name ;;
  }

  dimension: product_name {
    type: string
    sql: ${TABLE}.product_name ;;
  }

  dimension: brand {
    type: string
    sql: ${TABLE}.brand ;;
  }

  measure: units_sold {
    type: sum
    sql: ${TABLE}.units_sold ;;
  }

  measure: revenue_usd {
    type: sum
    sql: ${TABLE}.revenue_usd ;;
    value_format_name: usd
  }

  measure: gross_margin_usd {
    type: sum
    sql: ${TABLE}.gross_margin_usd ;;
    value_format_name: usd
  }

  measure: gross_margin_pct {
    type: number
    sql: SAFE_DIVIDE(${gross_margin_usd}, NULLIF(${revenue_usd}, 0)) ;;
    value_format_name: percent_1
    description: "Primary KPI for merchandising decisions (discount / push / discontinue)."
  }

  measure: avg_rating {
    type: average
    sql: ${TABLE}.avg_rating ;;
    value_format_name: "0.0"
  }

  measure: total_review_count {
    type: sum
    sql: ${TABLE}.review_count ;;
  }

  measure: units_per_order {
    type: average
    sql: ${TABLE}.units_per_order ;;
    value_format_name: "0.00"
  }
}
