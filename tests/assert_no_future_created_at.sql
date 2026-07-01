-- Singular test (custom SQL).
-- A singular test is a SELECT that returns the rows that should NOT exist.
-- If it returns 0 rows the test PASSES; if it returns any rows it FAILS.
-- Skypoint runs `dbt test` after `dbt run`, and results show in the "DBT Tests" tab.
--
-- This example fails if any customer has a created_at in the future.
select
    customer_id,
    created_at
from {{ ref('dim_customers') }}
where created_at > current_timestamp()
