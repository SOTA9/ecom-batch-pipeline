view: fct_order_items {
  sql_table_name: `analytics_ecommerce.fct_order_items` ;;

  dimension: order_item_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.order_item_key ;;
  }

  dimension: order_key { type: number hidden: yes sql: ${TABLE}.order_key ;; }
  dimension: product_key { type: number hidden: yes sql: ${TABLE}.product_key ;; }

  dimension: quantity {
    type: number
    sql: ${TABLE}.quantity ;;
  }

  dimension: unit_price_usd {
    type: number
    value_format_name: usd
    sql: ${TABLE}.unit_price_usd ;;
  }

  dimension: line_total_usd {
    type: number
    value_format_name: usd
    sql: ${TABLE}.line_total_usd ;;
  }

  measure: units_sold {
    type: sum
    sql: ${quantity} ;;
    description: "Total units sold — the core Product Performance dashboard KPI."
  }

  measure: line_item_revenue {
    type: sum
    sql: ${line_total_usd} ;;
    value_format_name: usd
  }

  measure: line_item_count {
    type: count
  }
}
