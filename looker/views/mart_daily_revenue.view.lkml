view: mart_daily_revenue {
  sql_table_name: `marts_ecommerce.mart_daily_revenue` ;;

  dimension: order_date {
    type: date
    sql: ${TABLE}.order_date ;;
  }

  dimension: category_name {
    type: string
    sql: ${TABLE}.category_name ;;
  }

  dimension: parent_category {
    type: string
    sql: ${TABLE}.parent_category ;;
  }

  dimension: country_code {
    type: string
    map_layer_name: countries
    sql: ${TABLE}.country_code ;;
  }

  measure: order_count {
    type: sum
    sql: ${TABLE}.order_count ;;
  }

  measure: unique_customers {
    type: sum
    sql: ${TABLE}.unique_customers ;;
  }

  measure: gross_revenue_usd {
    type: sum
    sql: ${TABLE}.gross_revenue_usd ;;
    value_format_name: usd
  }

  measure: net_revenue_usd {
    type: sum
    sql: ${TABLE}.net_revenue_usd ;;
    value_format_name: usd
    description: "Primary KPI for the Revenue Dashboard — reads the pre-aggregated mart for sub-second dashboard loads."
  }

  measure: cancelled_revenue_usd {
    type: sum
    sql: ${TABLE}.cancelled_revenue_usd ;;
    value_format_name: usd
  }

  measure: avg_order_value_usd {
    type: number
    sql: SAFE_DIVIDE(${net_revenue_usd}, NULLIF(${order_count}, 0)) ;;
    value_format_name: usd
  }
}
