view: dim_product {
  sql_table_name: `analytics_ecommerce.dim_product` ;;

  dimension: product_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.product_key ;;
  }

  dimension: source_product_id {
    type: number
    sql: ${TABLE}.source_product_id ;;
  }

  dimension: sku {
    type: string
    sql: ${TABLE}.sku ;;
  }

  dimension: product_name {
    type: string
    sql: ${TABLE}.product_name ;;
  }

  dimension: category_id {
    type: number
    hidden: yes
    sql: ${TABLE}.category_id ;;
  }

  dimension: brand {
    type: string
    sql: ${TABLE}.brand ;;
  }

  dimension: unit_price_usd {
    type: number
    value_format_name: usd
    sql: ${TABLE}.unit_price_usd ;;
  }

  dimension: cost_usd {
    type: number
    value_format_name: usd
    sql: ${TABLE}.cost_usd ;;
  }

  dimension: margin_usd {
    type: number
    value_format_name: usd
    sql: ${unit_price_usd} - ${cost_usd} ;;
  }

  dimension: is_active {
    type: yesno
    sql: ${TABLE}.is_active ;;
  }

  dimension: is_current {
    type: yesno
    sql: ${TABLE}.is_current ;;
  }

  measure: distinct_products {
    type: count_distinct
    sql: ${source_product_id} ;;
  }

  measure: avg_margin_pct {
    type: number
    sql: SAFE_DIVIDE(AVG(${margin_usd}), NULLIF(AVG(${unit_price_usd}), 0)) ;;
    value_format_name: percent_1
  }
}
