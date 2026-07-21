view: mart_customer_cohorts {
  sql_table_name: `marts_ecommerce.mart_customer_cohorts` ;;

  dimension: cohort_month {
    type: date_month
    sql: ${TABLE}.cohort_month ;;
  }

  dimension: order_month {
    type: date_month
    sql: ${TABLE}.order_month ;;
  }

  dimension: months_since_acquisition {
    type: number
    sql: ${TABLE}.months_since_acquisition ;;
  }

  measure: active_customers {
    type: sum
    sql: ${TABLE}.active_customers ;;
  }

  measure: cohort_revenue_usd {
    type: sum
    sql: ${TABLE}.cohort_revenue_usd ;;
    value_format_name: usd
  }
}
