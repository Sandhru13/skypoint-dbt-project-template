{#
  Use a model's `schema:` config EXACTLY as written (no <target_schema>_<custom>
  prefix). Models WITHOUT a `schema:` fall back to the profile's target schema.
  This lets you send each model to its own schema in the destination catalog.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
