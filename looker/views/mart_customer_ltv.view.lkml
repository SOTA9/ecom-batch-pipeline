view: mart_customer_ltv {
  sql_table_name: `marts_ecommerce.mart_customer_ltv` ;;

  dimension: customer_key {
    type: number
    primary_key: yes
    sql: ${TABLE}.customer_key ;;
  }

  dimension: tier {
    type: string
    sql: ${TABLE}.tier ;;
  }

  dimension: rfm_segment {
    type: string
    sql: ${TABLE}.rfm_segment ;;
    description: "Champions, At Risk, New / Growing, Lost, or Needs Attention."
  }

  dimension: first_order_date {
    type: date
    sql: ${TABLE}.first_order_date ;;
  }

  dimension: last_order_date {
    type: date
    sql: ${TABLE}.last_order_date ;;
  }

  dimension: recency_days {
    type: number
    sql: ${TABLE}.recency_days ;;
  }

  measure: customer_count {
    type: count_distinct
    sql: ${customer_key} ;;
  }

  measure: total_lifetime_revenue_usd {
    type: sum
    sql: ${TABLE}.lifetime_revenue_usd ;;
    value_format_name: usd
  }

  measure: avg_lifetime_revenue_usd {
    type: average
    sql: ${TABLE}.lifetime_revenue_usd ;;
    value_format_name: usd
  }

  measure: avg_recency_days {
    type: average
    sql: ${TABLE}.recency_days ;;
    value_format_name: "0"
  }

  measure: avg_lifetime_orders {
    type: average
    sql: ${TABLE}.lifetime_orders ;;
    value_format_name: "0.0"
  }
}