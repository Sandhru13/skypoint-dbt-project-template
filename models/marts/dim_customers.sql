-- Mart model: reference upstream models with ref(), not raw sources.
with customers as (
    select * from {{ ref('stg_customers') }}
)
select
    id            as customer_id,
    first_name,
    last_name,
    email,
    created_at
from customers
