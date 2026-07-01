-- Staging model: light cleanup of the raw source.
-- RULE: only select columns that actually exist in the source table, or the run
-- fails with UNRESOLVED_COLUMN. Check the source schema first.
with source as (
    select * from {{ source('raw', 'customers') }}
)
select
    id,
    first_name,
    last_name,
    email,
    created_at
from source
