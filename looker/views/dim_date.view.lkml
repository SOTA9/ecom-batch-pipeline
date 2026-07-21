view: dim_date {
  sql_table_name: `analytics_ecommerce.dim_date` ;;

  dimension: date_key {
    primary_key: yes
    hidden: yes
    type: number
    sql: ${TABLE}.date_key ;;
  }

  dimension_group: date {
    type: time
    timeframes: [raw, date, week, month, quarter, year, day_of_week]
    sql: ${TABLE}.date_day ;;
  }

  dimension: is_weekend {
    type: yesno
    sql: ${TABLE}.is_weekend ;;
  }

  dimension: fiscal_year {
    type: number
    sql: ${TABLE}.fiscal_year ;;
  }
}
