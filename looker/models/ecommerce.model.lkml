connection: "bigquery_ecommerce_prod"  # dev's copy has this swapped to bigquery_ecommerce_dev
                                        # automatically by scripts/sync_looker_repo.sh during CI —
                                        # this file is the prod source of truth, don't hand-edit per env

include: "/views/*.view.lkml"

datagroup: ecom_gold_default {
  # Triggers a Looker cache rebuild only after the Gold DAG's daily 03:00 UTC
  # run has actually landed new data — avoids serving stale cached results
  # AND avoids re-querying BigQuery on every dashboard load (cost control).
  sql_trigger: SELECT MAX(check_run_at) FROM `analytics_ecommerce.data_quality_log` ;;
  max_cache_age: "26 hours"
}

persist_with: ecom_gold_default

explore: fct_orders {
  label: "Orders"
  description: "Order-grain fact. Start here for revenue, AOV, cancellation rate."

  # Cost guardrail: fct_orders is the raw, unaggregated fact — unlike the
  # mart_* explores it is NOT pre-aggregated, so an unfiltered ad hoc Explore
  # here scans the entire order history. This mirrors require_partition_filter
  # = true already enforced on Bronze at the BigQuery layer (see
  # infrastructure/bigquery.tf and docs/cost_optimization.md) — Looker gets
  # the same discipline so analysts can't bypass it from the Explore UI.
  # Dashboard tiles that listen to their own date filter (e.g.
  # revenue_overview's date_filter -> fct_orders.order_date) override this
  # default with the user-selected range.
  always_filter: {
    filters: [fct_orders.order_date: "90 days"]
  }

  join: dim_customer {
    type: left_outer
    relationship: many_to_one
    sql_on: ${fct_orders.customer_key} = ${dim_customer.customer_key} ;;
  }

  join: dim_date {
    type: left_outer
    relationship: many_to_one
    sql_on: ${fct_orders.order_date_key} = ${dim_date.date_key} ;;
  }

  join: dim_geography {
    type: left_outer
    relationship: many_to_one
    sql_on: ${fct_orders.geography_key} = ${dim_geography.geography_key} ;;
  }

  join: dim_payment_method {
    type: left_outer
    relationship: many_to_one
    sql_on: ${fct_orders.payment_method_key} = ${dim_payment_method.payment_method_key} ;;
  }

  join: fct_order_items {
    type: left_outer
    relationship: one_to_many
    sql_on: ${fct_orders.order_key} = ${fct_order_items.order_key} ;;
  }

  join: dim_product {
    type: left_outer
    relationship: many_to_one
    sql_on: ${fct_order_items.product_key} = ${dim_product.product_key} ;;
  }

  join: dim_product_category {
    type: left_outer
    relationship: many_to_one
    sql_on: ${dim_product.category_id} = ${dim_product_category.source_category_id}
      and ${dim_product_category.is_current} ;;
  }
}

explore: mart_daily_revenue {
  label: "Revenue (Pre-Aggregated)"
  description: "Fast path for revenue dashboards — reads the pre-aggregated mart, not raw facts."
}

explore: mart_customer_cohorts {
  label: "Customer Cohorts & Retention"
}

explore: mart_product_performance {
  label: "Product Performance"
  description: "Merchandising KPIs: units sold, revenue, gross margin %, and review sentiment per product per month."
}

explore: mart_customer_ltv {
  label: "Customer LTV & RFM Segments"
  description: "One row per customer: lifetime value, recency, and a plain-language RFM segment (Champions, At Risk, Lost) for retention targeting."
}

explore: mart_basket_affinity {
  label: "Product Affinity (Basket Analysis)"
  description: "Which products are bought together, with support/confidence — for cross-sell and bundle decisions. Analyst explore, not a fixed dashboard."
}

explore: mart_geo_performance {
  label: "Regional Performance"
  description: "Revenue and order trends by country/region, for regional marketing and logistics prioritization."
}