# Skypoint dbt Project Template & Structure Guide

This repository is a **ready-to-copy template** and a **complete rulebook** for building a
dbt project that runs on **Skypoint Transformations** (the "DBT" tab under Dataflow → Transform).

> **Goal of this doc:** anyone — even a 1-month-experience junior, or Claude/an AI assistant —
> should be able to build a correct dbt repo from this README **without asking any questions**.
> Every rule, file, and value is spelled out. Follow it top to bottom.

---

## 0. TL;DR — the 6 rules that matter most

1. **`dbt_project.yml` MUST be at the repository ROOT.** Not in a `dbt/` subfolder. This is the #1 cause of failures.
2. **`profile:` in `dbt_project.yml` MUST be `default`.** The runner generates the connection profile named `default` at run time.
3. **Do NOT commit a `profiles.yml`** with credentials. Skypoint injects the connection (Databricks/Snowflake + catalog/schema) automatically.
4. **Add the `generate_schema_name` macro** (included here) so each model can write to its own schema.
5. **Every column a model selects must exist in its source table.** A missing column fails the run with `UNRESOLVED_COLUMN`.
6. **Generate a GitHub token of the right type** (see §7) and paste it in the Skypoint UI.

If you only do these 6 things right, the run works.

---

## 1. What Skypoint does with your repo (so the structure makes sense)

When you click **Run** in Skypoint, the runner:
1. **Clones your repo** (the branch you configured) into a working folder.
2. Expects **`dbt_project.yml` at the clone root**, then generates a `profiles.yml` with a profile named **`default`** (Databricks/Snowflake connection + the environment's catalog/schema injected).
3. Runs `dbt deps` (only if `packages.yml`/`dependencies.yml` exists).
4. Runs `dbt ls --target <env> --resource-type model` to discover models.
5. Runs `dbt run --target <env> --model +<your_model>` then `dbt test` for the selected model.

`<env>` is `dev`, `qa`, or `prod` — **you do not manage these**; the same profile serves all three and Skypoint injects the right catalog/schema per environment. Never hardcode credentials or a specific target.

---

## 2. Required folder structure (copy this exactly)

```
<repo-root>/
├── dbt_project.yml            ← REQUIRED, at the ROOT. profile: 'default'
├── packages.yml               ← optional deps (empty list if none)
├── .gitignore                 ← ignore target/, dbt_packages/, logs/
├── macros/
│   └── generate_schema_name.sql   ← REQUIRED (per-model schema behavior)
├── models/
│   ├── sources.yml            ← declares your raw/source tables (catalog + schema)
│   ├── models.yml             ← per-model config (destination catalog + own schema)
│   ├── staging/
│   │   └── stg_*.sql          ← light cleanup of sources (select from source())
│   └── marts/
│       └── dim_*.sql / fct_*.sql  ← business models (build on staging via ref())
├── seeds/                     ← optional CSV seed files
├── snapshots/                 ← optional snapshots
├── analyses/                  ← optional ad-hoc analyses
└── tests/                     ← optional singular tests
```

> ❌ **WRONG** (this fails — the runner can't find `dbt_project.yml`):
> ```
> <repo-root>/
> └── dbt/
>     ├── dbt_project.yml       ← too deep! must be at the repo root
>     └── models/
> ```
> If your repo also holds non-dbt stuff (docs, CI, scripts), that's fine — keep the **dbt project files at the root** alongside them; just don't nest `dbt_project.yml` inside a subfolder.

---

## 3. What goes in each file/folder

### `dbt_project.yml` (root, required)
Defines the project. Key rules: `name: 'default'`, `profile: 'default'`, and the standard `*-paths`. See the file in this repo — copy it as-is; you rarely need to change anything except `version`.

### `packages.yml` (optional)
dbt package dependencies. If you have none, use `packages: []`. If present, the runner runs `dbt deps` before the run.

### `macros/generate_schema_name.sql` (required)
Makes a model's `schema:` config be used **exactly** (no `<target>_<custom>` prefix), so each model lands in its own schema. Models without a `schema:` fall back to the environment's default schema. **Copy this file as-is.**

### `models/sources.yml` (required if you read raw tables)
Declares your **raw/bronze** input tables that already exist in the destination:
- `database:` = the **catalog** (usually `<name>_main`, e.g. `acme_sandbox_main`)
- `schema:` = the schema holding the raw tables (e.g. `acme_sandbox`)
- each `tables:` entry: `name` (what you reference) + `identifier` (the real table name)
You then read them in models with `{{ source('raw', 'customers') }}`.

### `models/models.yml` (recommended)
Per-model config: `materialized: table`, `database:` = your destination **catalog**, and `schema:` = **that model's own destination schema**. This is what lets each model write to a separate schema.

### `models/**/*.sql` (your models)
- **staging** (`stg_*`): select from `{{ source(...) }}`, light renames/casts. **Only select columns that exist in the source.**
- **marts** (`dim_*`, `fct_*`): build on staging models via `{{ ref('stg_...') }}` — not raw sources.
- The filename (minus `.sql`) is the model name and must match the `name:` in `models.yml`.

### `seeds/`, `snapshots/`, `analyses/`, `tests/`
Optional standard dbt directories. Keep them (even empty, with a `.gitkeep`) so the structure is consistent. `tests/` holds **singular tests** — see §4a.

---

## 4a. Testing — where tests live

dbt has **two kinds of tests**, in **two different places**:

### 1) Generic / column tests → in your YAML (`models/models.yml`)
The built-ins (`not_null`, `unique`, `accepted_values`, `relationships`) go **under each model's columns** — not as separate files:

```yaml
models:
  - name: dim_customers
    config:
      materialized: table
      database: <your_catalog>_main
      schema: dim_customers
    columns:
      - name: customer_id
        tests:
          - unique
          - not_null
      - name: email
        tests:
          - not_null
```

### 2) Singular / custom-SQL tests → in the `tests/` folder
A singular test is a **`.sql` file in `tests/`** that returns the rows that **should NOT exist**.
If it returns **0 rows the test passes**; if it returns **any rows it fails**. Example (included in this repo as `tests/assert_no_future_created_at.sql`):

```sql
-- tests/assert_no_future_created_at.sql — fails if any customer has a future created_at
select
    customer_id,
    created_at
from {{ ref('dim_customers') }}
where created_at > current_timestamp()
```

**How Skypoint runs them:** after `dbt run`, the runner executes `dbt test --target <env> --model +<model>`, so both kinds run automatically for the model you execute. Results (pass / fail / error per test) appear under the **"DBT Tests"** tab in the UI.

---

## 4. Catalog & schema — how the destination is addressed

- **Catalog** (`database:` in dbt) is where everything lives — convention is `<name>_main` (e.g. `acme_sandbox_main`).
- **Source schema** = where your raw tables are (e.g. `acme_sandbox`).
- **Model schemas** = each model writes to its own schema (its `schema:` in `models.yml`), created under the catalog at run time.

Set the **same catalog** in both `sources.yml` (`database:`) and `models.yml` (`database:`). Only the schemas differ (one source schema; one schema per model).

> **"Keep the destination schema for new tables as it is"** = leave each model's `schema:` (e.g. `dim_customers`) unchanged when you only need to repoint the **catalog/source**.

---

## 5. Common failures and how to avoid them

| Symptom in the run log | Cause | Fix |
|------------------------|-------|-----|
| `dbt ls ... exit status 2` then `'NoneType' object has no attribute 'keys'` | `dbt_project.yml` not at the repo root (in a `dbt/` subfolder) | Move the dbt project to the **root** |
| `Could not find profile named ...` | `profile:` in `dbt_project.yml` isn't `default` | Set `profile: 'default'` |
| `UNRESOLVED_COLUMN ... 'x' cannot be resolved` | A model selects a column that doesn't exist in the source | Remove/rename the column; only select columns that exist |
| `PERMISSION_DENIED` / `Catalog '...' not found` | Wrong catalog/schema in `sources.yml`/`models.yml` | Point them at the correct catalog + schema |
| `git_auth_method=https_pat requires an https:// repo URL` | GitHub configured but URL is an SSH/ADO URL | Use the **HTTPS** GitHub URL (`https://github.com/org/repo.git`) |
| `invalid credential` on Connect | Wrong token type / no repo access / SSO not authorized | See §7 |

---

## 6. Git provider notes

- **GitHub** → authenticate with a **Personal Access Token (HTTPS)**. Use the **HTTPS** repo URL: `https://github.com/<org>/<repo>.git`.
- **Azure DevOps** → uses an **SSH deploy key** (shown in the Skypoint UI; add it to your ADO repo). Use the SSH URL: `git@ssh.dev.azure.com:v3/<org>/<project>/<repo>`.
- All instances of a tenant share **one repository URL** (they can point at different branches, but not different repos).

---

## 7. GitHub token — which type to generate (step by step)

You need a token that can **read the repository contents** over HTTPS.

### Option A — Classic Personal Access Token (simplest, recommended)
1. GitHub → click your avatar → **Settings**.
2. **Developer settings** (bottom left) → **Personal access tokens** → **Tokens (classic)**.
3. **Generate new token → Generate new token (classic)**.
4. **Note:** e.g. `skypoint-dbt`. **Expiration:** set a sensible date (e.g. 90 days).
5. **Select scope:** check **`repo`** (Full control of private repositories). *(For a public repo, `public_repo` is enough — but `repo` always works.)*
6. **Generate token** → **copy it now** (you won't see it again).
7. If your org uses **SSO**: on the token list, click **Configure SSO / Authorize** and authorize it for the org, or GitHub returns "invalid credential."
8. Paste the token into the Skypoint **Personal access token** field and click **Validate**.

### Option B — Fine-grained Personal Access Token (least privilege)
1. Settings → Developer settings → **Personal access tokens** → **Fine-grained tokens** → **Generate new token**.
2. **Resource owner:** the org that owns the repo. **Repository access:** *Only select repositories* → pick your repo.
3. **Repository permissions:** set **Contents: Read-only** (Metadata: Read is added automatically). Nothing else is required.
4. Set an expiration, **Generate**, **copy the token**.
5. Fine-grained tokens on an org may require **org approval** before they work — an org admin approves it under the org's PAT settings.
6. Paste into Skypoint and **Validate**.

**Which to pick:** Classic `repo`-scoped token is the fastest and most reliable. Use fine-grained only if your org policy requires least privilege (and be ready for the org-approval step).

> 🔒 Treat the token like a password. Never commit it. Rotate it if it leaks. Skypoint stores it in Azure Key Vault and never shows it again.

---

## 8. Build-from-scratch checklist (hand this to Claude or a junior)

To create a brand-new repo from nothing, produce **exactly** these files with these contents:

- [ ] `dbt_project.yml` at the **root**, with `name: 'default'` and `profile: 'default'` (copy from this template).
- [ ] `macros/generate_schema_name.sql` (copy verbatim from this template).
- [ ] `models/sources.yml` — set `database:` to `<catalog>_main` and `schema:` to your source schema; list your raw tables.
- [ ] `models/models.yml` — one entry per model: `materialized: table`, `database:` = your catalog, `schema:` = that model's own schema.
- [ ] `models/staging/stg_*.sql` — select from `{{ source(...) }}`, only existing columns.
- [ ] `models/marts/*.sql` — build on staging via `{{ ref(...) }}`.
- [ ] `packages.yml` (`packages: []` if none).
- [ ] `.gitignore` with `target/`, `dbt_packages/`, `logs/`.
- [ ] `seeds/`, `snapshots/`, `analyses/` (empty is fine, with `.gitkeep`).
- [ ] `tests/` — add singular `.sql` tests here (see §4a); add column/generic tests under model columns in `models/models.yml`.
- [ ] Commit and push to a branch (e.g. `main`).
- [ ] In Skypoint: set the **HTTPS repo URL**, the **branch**, paste the **GitHub PAT** (§7), **Validate**, **Connect**, **Run**.

If all boxes are checked, the run will clone, discover models, and materialize each model into its own schema under your catalog.

---

## 9. This repo IS a working template

Every file described above is present here. To start a new project: **copy this repo's contents**, then edit
`models/sources.yml`, `models/models.yml`, and add your own `models/**/*.sql`. Leave
`dbt_project.yml` and `macros/generate_schema_name.sql` unchanged.
