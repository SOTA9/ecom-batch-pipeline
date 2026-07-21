-- BRONZE LAYER DDL: raw_ecommerce dataset

CREATE SCHEMA IF NOT EXISTS raw_ecommerce
OPTIONS (location = 'US');

CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_orders (
  id                  INT64,
  customer_id         INT64,
  status              STRING,
  total_amount        STRING,
  currency_code       STRING,
  shipping_address_id INT64,
  billing_address_id  INT64,
  payment_method      STRING,
  discount_code       STRING,
  created_at          TIMESTAMP,
  updated_at          TIMESTAMP,
  shipped_at          TIMESTAMP,
  delivered_at        TIMESTAMP,
  cancelled_at        TIMESTAMP,
  _extracted_at       TIMESTAMP NOT NULL,
  _ingested_at        TIMESTAMP NOT NULL,
  _ingested_date      DATE NOT NULL,
  _source_file        STRING,
  _batch_id           STRING,
  _row_hash           STRING
)
PARTITION BY _ingested_date
CLUSTER BY id
OPTIONS (
  require_partition_filter = true,
  partition_expiration_days = 90    -- cost control: hot storage 90d, then archived off GCS separately
);


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_order_items (
  id            INT64,
  order_id      INT64,
  product_id    INT64,
  quantity      INT64,
  unit_price    STRING,
  line_total    STRING,
  created_at    TIMESTAMP,
  updated_at    TIMESTAMP,
  _extracted_at TIMESTAMP NOT NULL,
  _ingested_at  TIMESTAMP NOT NULL,
  _ingested_date DATE NOT NULL,
  _source_file  STRING,
  _batch_id     STRING,
  _row_hash     STRING
)
PARTITION BY _ingested_date
CLUSTER BY order_id
OPTIONS (require_partition_filter = true, partition_expiration_days = 90);


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_customers (
  id               INT64,
  email            STRING,
  full_name        STRING,
  phone            STRING,
  tier             STRING,
  segment          STRING,
  is_email_opt_in  BOOL,
  is_active        BOOL,
  country_code     STRING,
  created_at       TIMESTAMP,
  updated_at       TIMESTAMP,
  _extracted_at    TIMESTAMP NOT NULL,
  _ingested_at     TIMESTAMP NOT NULL,
  _ingested_date   DATE NOT NULL,
  _source_file     STRING,
  _batch_id        STRING,
  _row_hash        STRING
)
PARTITION BY _ingested_date
CLUSTER BY id
OPTIONS (require_partition_filter = true, partition_expiration_days = 90);


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_products (
  id             INT64,
  sku            STRING,
  product_name   STRING,
  category_id    INT64,
  brand          STRING,
  unit_price     STRING,
  cost           STRING,
  is_active      BOOL,
  weight_kg      FLOAT64,
  created_at     TIMESTAMP,
  updated_at     TIMESTAMP,
  _extracted_at  TIMESTAMP NOT NULL,
  _ingested_at   TIMESTAMP NOT NULL,
  _ingested_date DATE NOT NULL,
  _source_file   STRING,
  _batch_id      STRING,
  _row_hash      STRING
)
PARTITION BY _ingested_date
CLUSTER BY id
OPTIONS (require_partition_filter = true, partition_expiration_days = 90);


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_product_categories (
  id               INT64,
  category_name    STRING,
  parent_category  STRING,
  updated_at       TIMESTAMP,
  _extracted_at    TIMESTAMP NOT NULL,
  _ingested_at     TIMESTAMP NOT NULL,
  _ingested_date   DATE NOT NULL,
  _source_file     STRING,
  _batch_id        STRING,
  _row_hash        STRING
)
PARTITION BY _ingested_date
CLUSTER BY id
OPTIONS (require_partition_filter = false, partition_expiration_days = 90);  -- tiny dim, filter not required


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_addresses (
  id             INT64,
  customer_id    INT64,
  country_code   STRING,
  region         STRING,
  city           STRING,
  postal_code    STRING,
  updated_at     TIMESTAMP,
  _extracted_at  TIMESTAMP NOT NULL,
  _ingested_at   TIMESTAMP NOT NULL,
  _ingested_date DATE NOT NULL,
  _source_file   STRING,
  _batch_id      STRING,
  _row_hash      STRING
)
PARTITION BY _ingested_date
CLUSTER BY customer_id
OPTIONS (require_partition_filter = true, partition_expiration_days = 90);


CREATE TABLE IF NOT EXISTS raw_ecommerce.raw_postgres_reviews (
  id             INT64,
  product_id     INT64,
  customer_id    INT64,
  rating         INT64,
  review_text    STRING,
  created_at     TIMESTAMP,
  _extracted_at  TIMESTAMP NOT NULL,
  _ingested_at   TIMESTAMP NOT NULL,
  _ingested_date DATE NOT NULL,
  _source_file   STRING,
  _batch_id      STRING,
  _row_hash      STRING
)
PARTITION BY _ingested_date
CLUSTER BY product_id
OPTIONS (require_partition_filter = true, partition_expiration_days = 90);


-- Watermark control table (also created programmatically by
-- watermark_manager.py : kept here too for infra-as-code completeness)

CREATE TABLE IF NOT EXISTS raw_ecommerce.pipeline_watermarks (
  table_name      STRING NOT NULL,
  watermark_col   STRING,
  last_watermark  TIMESTAMP,
  last_batch_id   STRING,
  last_run_at     TIMESTAMP,
  rows_extracted  INT64,
  status          STRING
);
