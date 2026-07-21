view: dim_product_category {
  sql_table_name: `analytics_ecommerce.dim_product_category` ;;

  dimension: category_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.category_key ;;
  }

  dimension: source_category_id {
    type: number
    hidden: yes
    sql: ${TABLE}.source_category_id ;;
  }

  dimension: category_name {
    type: string
    sql: ${TABLE}.category_name ;;
  }

  dimension: parent_category {
    type: string
    sql: ${TABLE}.parent_category ;;
  }

  dimension: is_current {
    type: yesno
    sql: ${TABLE}.is_current ;;
  }
}
