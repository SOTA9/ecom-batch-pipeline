view: fct_orders {
  sql_table_name: `analytics_ecommerce.fct_orders` ;;

  dimension: order_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.order_key ;;
  }

  dimension: order_id {
    type: number
    sql: ${TABLE}.order_id ;;
  }

  dimension: customer_key { type: number hidden: yes sql: ${TABLE}.customer_key ;; }
  dimension: geography_key { type: number hidden: yes sql: ${TABLE}.geography_key ;; }
  dimension: order_date_key { type: number hidden: yes sql: ${TABLE}.order_date_key ;; }
  dimension: payment_method_key { type: number hidden: yes sql: ${TABLE}.payment_method_key ;; }

  dimension: status {
    type: string
    sql: ${TABLE}.status ;;
  }

  dimension: discount_code {
    type: string
    sql: ${TABLE}.discount_code ;;
  }

  dimension: is_cancelled {
    type: yesno
    sql: ${TABLE}.is_cancelled ;;
  }

  dimension_group: order {
    type: time
    timeframes: [raw, date, week, month, quarter, year]
    sql: ${TABLE}.order_date ;;
  }

  dimension: total_amount_usd {
    type: number
    value_format_name: usd
    sql: ${TABLE}.total_amount_usd ;;
  }

  dimension: delivery_hours {
    type: number
    sql: ${TABLE}.delivery_hours ;;
  }

  # ---------------------------------------------------------------------
  # MEASURES — every business metric is defined ONCE here. Analysts build
  # dashboards on top of these; they never redefine "revenue" themselves.
  # ---------------------------------------------------------------------

  measure: order_count {
    type: count_distinct
    sql: ${order_id} ;;
    filters: [status: "-CANCELLED"]
    description: "Count of non-cancelled orders."
  }

  measure: gross_revenue {
    type: sum
    sql: ${total_amount_usd} ;;
    value_format_name: usd
    description: "Total order value including cancelled orders."
  }

  measure: net_revenue {
    type: sum
    sql: ${total_amount_usd} ;;
    filters: [status: "-CANCELLED"]
    value_format_name: usd
    description: "Revenue excluding cancelled orders — the primary revenue KPI."
  }

  measure: cancelled_revenue {
    type: sum
    sql: ${total_amount_usd} ;;
    filters: [status: "CANCELLED"]
    value_format_name: usd
  }

  measure: average_order_value {
    type: number
    sql: SAFE_DIVIDE(${net_revenue}, NULLIF(${order_count}, 0)) ;;
    value_format_name: usd
    description: "Net revenue / non-cancelled order count."
  }

  measure: cancellation_rate {
    type: number
    sql: SAFE_DIVIDE(COUNTIF(${status} = 'CANCELLED'), COUNT(*)) ;;
    value_format_name: percent_2
  }

  measure: avg_delivery_hours {
    type: average
    sql: ${delivery_hours} ;;
    value_format_name: decimal_1
    description: "Average hours from order creation to delivery — feeds the Fulfillment SLA dashboard."
  }

  measure: unique_customers {
    type: count_distinct
    sql: ${customer_key} ;;
  }
}
