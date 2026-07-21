view: dim_payment_method {
  sql_table_name: `analytics_ecommerce.dim_payment_method` ;;

  dimension: payment_method_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.payment_method_key ;;
  }

  dimension: payment_method {
    type: string
    sql: ${TABLE}.payment_method ;;
  }

  dimension: display_name {
    type: string
    sql: ${TABLE}.display_name ;;
  }
}
