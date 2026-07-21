view: mart_basket_affinity {
  sql_table_name: `marts_ecommerce.mart_basket_affinity` ;;

  dimension: product_name_a {
    type: string
    sql: ${TABLE}.product_name_a ;;
    label: "Product A"
  }

  dimension: product_name_b {
    type: string
    sql: ${TABLE}.product_name_b ;;
    label: "Product B (bought with A)"
  }

  measure: co_occurrence_orders {
    type: sum
    sql: ${TABLE}.co_occurrence_orders ;;
    label: "Orders containing both products"
  }

  measure: avg_support {
    type: average
    sql: ${TABLE}.support ;;
    value_format_name: percent_2
    description: "Share of all orders containing this exact pair."
  }

  measure: avg_confidence_a_implies_b {
    type: average
    sql: ${TABLE}.confidence_a_implies_b ;;
    value_format_name: percent_1
    description: "Of orders containing Product A, the share that also contain Product B."
  }
}