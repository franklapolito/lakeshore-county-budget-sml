# Demo assets

Smoke tests and a metadata layer for this demo, added 2026-11-30. Nothing in this folder is SML: AtScale
ignores it, so it does not change the deployed model.

| Path | What it is |
|---|---|
| `nlq_smoke_tests.sql` | One query per demo question (NLQ), plus checks, written against the raw Snowflake tables. Each has an `Expect:` line with the answer the demo should give. |
| `metadata/catalog.yaml` | Agent-readable description of the data: tables, columns, allowed values, joins, metric formulas, glossary, NLQ-to-field mapping. The source of truth for everything else in `metadata/` and `snowflake/`. |
| `metadata/catalog.json`, `dbt/`, `osi/`, `atlan/` | The same catalog rendered for other tools; see `metadata/README.md`. |
| `snowflake/05_metadata.sql` | Table and column COMMENTs for the existing Snowflake tables. Changes no data. |
| `snowflake/06_tags.sql` | Optional tags. |

## Smoke tests

Run from this folder: snow sql -c <connection> -f nlq_smoke_tests.sql.
Compare each result with its `Expect:` line; a difference is either a data change or a model bug.

**Last run:** EXECUTED 2026-11-28 against Snowflake (read-only, one statement at a time): 13 of 13 statements returned rows, and every checkable result matches its Expect: line. Every Expect: line carries the answer the AtScale demo2 model (atscale_catalogs.lakeshore_county_budget_catalog.lakeshore_county_budget) returned through the AtScale MCP server on 2026-11-26, and agrees with context/nlqs.md unless a line says otherwise.

## Metadata

Applies comments only; it changes no data:

```bash
snow sql -c <connection> -f snowflake/05_metadata.sql
# optional, needs CREATE TAG / APPLY TAG privileges:
snow sql -c <connection> -f snowflake/06_tags.sql
```

`catalog.yaml` describes the model as deployed on demo2 on 2026-11-26. If this PR also changes model
metrics, the catalog notes about those issues describe the old behavior until the catalog is re-rendered
after redeploying. To change it, edit `catalog.yaml` and re-render with the `use-case-bundle-generator`
skill (`scripts/emit_metadata.py`); never edit the rendered files by hand.
