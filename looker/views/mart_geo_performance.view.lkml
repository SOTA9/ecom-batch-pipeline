view: mart_geo_performance {
  sql_table_name: `marts_ecommerce.mart_geo_performance` ;;

  dimension: order_date {
    type: date
    sql: ${TABLE}.order_date ;;
  }

  dimension: country_code {
    type: string
    sql: ${TABLE}.country_code ;;
  }

  dimension: region {
    type: string
    sql: ${TABLE}.region ;;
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

  measure: avg_order_value_usd {
    type: average
    sql: ${TABLE}.avg_order_value_usd ;;
    value_format_name: usd
  }
}