view: dim_geography {
  sql_table_name: `analytics_ecommerce.dim_geography` ;;

  dimension: geography_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.geography_key ;;
  }

  dimension: country_code {
    type: string
    map_layer_name: countries
    sql: ${TABLE}.country_code ;;
  }

  dimension: region {
    type: string
    sql: ${TABLE}.region ;;
  }

  dimension: city {
    type: string
    sql: ${TABLE}.city ;;
  }
}
