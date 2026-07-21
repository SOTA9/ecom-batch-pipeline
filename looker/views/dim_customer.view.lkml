view: dim_customer {
  sql_table_name: `analytics_ecommerce.dim_customer` ;;

  dimension: customer_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.customer_key ;;
  }

  dimension: source_customer_id {
    type: number
    sql: ${TABLE}.source_customer_id ;;
  }

  dimension: tier {
    type: string
    sql: ${TABLE}.tier ;;
    description: "Point-in-time tier — join filters to is_current for 'today', or leave unfiltered for 'tier at time of order' via fct_orders."
  }

  dimension: segment {
    type: string
    sql: ${TABLE}.segment ;;
  }

  dimension: is_email_opt_in {
    type: yesno
    sql: ${TABLE}.is_email_opt_in ;;
  }

  dimension: is_active {
    type: yesno
    sql: ${TABLE}.is_active ;;
  }

  dimension: country_code {
    type: string
    map_layer_name: countries
    sql: ${TABLE}.country_code ;;
  }

  dimension: is_current {
    type: yesno
    sql: ${TABLE}.is_current ;;
    description: "TRUE = this is the customer's present-day attribute row (SCD Type 2)."
  }

  dimension_group: valid {
    type: time
    timeframes: [raw, date]
    sql: ${TABLE}.valid_from ;;
  }

  dimension_group: customer_created {
    type: time
    timeframes: [raw, date, month, year]
    sql: ${TABLE}.customer_created_at ;;
  }

  measure: distinct_customers {
    type: count_distinct
    sql: ${source_customer_id} ;;
  }
}
