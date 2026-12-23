# CLAUDE.md --- nemo

Base R package providing R6 classes (`Tool`, `Workflow`, `Config`) inherited by
all tidywf parsing R packages (tidywigits, tidydragen, tidypcgr, tidygpg), plus
the shared CLI, writers, s3sync and the workflow dispatch table. For deep
context use the routing table in `tidywf/.claude/CLAUDE.md` --- auto-loaded by
Claude Code from the parent directory.

## Structure

```
nemo
├── air.toml                       # config for code formatting
├── data-raw/fake_tool1.R          # for example data construction
├── deploy/conda                   # conda: envs for CI, recipe with deps for R pkg, lock file
├── DESCRIPTION                    # keep in sync with conda recipe deps
├── inst
│   ├── cli/nemo.R                 # cli entry point
│   ├── config/tools/tool1         # example schema.yaml (table7 = fan-out)
│   ├── doc-templates              # documentation templates in qmd/md, used in docs, README and other child pkgs
│   ├── extdata                    # test/CI example data via system.file(); tool1_outputs/ = table7 fan-out
│   └── scripts                    # for random scripts
├── Makefile                       # Makefile, keep repetitive commands in here
├── man                            # ignore (Rd files)
├── NAMESPACE                      # NAMESPACE
├── nogit                          # ignore
├── pkgdown                        # pkgdown config and extra.scss
├── R                              # R code
├── README.qmd                     # README.md gets rendered via this
├── README.md                      # do not edit this, see README.qmd
├── tests                          # test scripts
└── vignettes                      # articles for pkgdown website
```

## Reference implementations

`Tool1` (`R/Tool1.R`) and `Workflow1` (`R/Workflow1.R`) are the canonical
examples --- follow these when creating new tools or workflows. They demonstrate
the full pattern: schema config, file discovery, raw parsing, and tidy output.
`Tool1$tidy_table7()` is the fan-out example (one file → `table7main` +
`table7dp`, declared under `outputs:`).

`Nextflow` (`R/Nextflow.R`) is nemo's one real tool: generic Nextflow
`pipeline_info/` reports (execution report HTML → `trace` + `summary` + `run`
fan-out, `params_*.json`, `software_versions.yml` or
`nf_core_<pipeline>_software_mqc_versions.yml` from oncoanalyser 3.0.0).
Gotchas:

- The report's data is a JavaScript assignment (`window.data = {...};`), not
  JSON: Nextflow writes `\'`, which JSON rejects. `nf_exec_report_data()` drops
  the backslash of any non-JSON escape (JavaScript semantics) before parsing.
- `run` is scraped from the report's rendered summary section (not
  `window.data`) by `nf_exec_report_header()`: only that HTML slice (not the 3
  MB of inline JS) is parsed with xml2, fields found by XPath on the
  `<dt>`/`<dd>` pairs, alert class and progress-bar titles of Nextflow's
  `ReportTemplate.html` (xml2 decodes the entities Nextflow's `escapeHtml4`
  writes, incl. non-ASCII); regex only inside values (CPU-hours, version).
  Optional template fields (manifest, repository, container, Wave/Fusion,
  failed-run error) are NA when absent. Report dates have no zone (head-node
  local time), kept as zone-less ISO 8601.
- `software_versions.yml` is read with scalar handlers kept as text (version
  `2.10` would otherwise become `2.1`); `null` versions become `NA`.
- Run-scoped: `refine_files()` blanks the prefix → `nextflow_<table>[_N]`.
- Built for subclassing (e.g. a tidywigits `Oncoanalyser`): `initialize()` takes
  `name`/`pkg`, so the subclass brings its own schema and inherits the parse
  helpers.
- Fixtures (`inst/extdata/nextflow/oa_*`) are slimmed, scrubbed oncoanalyser
  runs: report JS/CSS libraries stripped, trace cut to a few tasks.
  `oa_wgts_v3.0.0` comes from the public nf-core AWS megatest bucket. Rebuild
  with `tidywigits/nogit/oa_pipeline_info/_scripts/build_nextflow_fixtures.py`.

## ftypes

Built-in ftypes (`tsv`, `csv`, `tsv-nohead`, `tsv-keyvalue`) and child
`extra_ftypes()`: `tidywf/docs/r-pkg/schema.md` → *File Types*.

## Subclass hooks

Extension points a `Tool` subclass may override in `private`:

- `extra_ftypes()` --- register pkg-specific ftype parsers, checked before the
  built-ins; unknown ftypes fall through to `nemo_stop`.
- `refine_files(files)` --- adjust the matched-files tibble inside
  `compute_files()`, applied to the **base prefix before** the disambiguation
  passes. Use it to fold a semantic distinction (e.g. germline/somatic) into
  `prefix` so those files no longer collide and don't pick up a spurious
  `_2`/`_3`. Receives
  `parser/bname/size/lastmodified/path/pattern/prefix/tool_parser`; default is a
  no-op. `Linx`/`Purple`/`Sage` in tidywigits and `DragenTool`/`DragenBcl`/
  `DragenTso` in tidydragen, `InteropTool` in tidygpg and nemo's own `Nextflow`
  override it.

## Critical gotchas

- Open bugs/follow-ups: `.claude/TODO.md` (notably `wf_is_tool_subclass()`
  rejecting `inherit = nemo::Tool`; children import `Tool`/`Workflow` instead)
- Schema methods (`get_schema_raw`, `get_schema_tidy`, `get_col_map`) live on
  `Config`, not `Tool`. In subclass `tidy_*` methods use
  `self$config$get_col_map(...)`
- Use accessor methods, not direct field access: `list_files()` not `$files`,
  `get_tbls()` not `$tbls`.
- `parse_<table>()`/`tidy_<table>()` are dispatched by schema table name, and
  `Tool$initialize()` errors if a `parse_*`/`tidy_*` method matches no table
  (`check_method_names()`).
- **Fan-out = `outputs:`** under the file table in `schema.yaml` (rules in
  `tidywf/docs/r-pkg/schema.md` → *Fan-out*). `dispatch_tidy()` requires a
  custom `tidy_<table>()` for such a table and runs `check_outputs()` on its
  result: exactly the declared outputs, each matching one schema version's
  columns (in order, unless `shape: 'subset'`) and types. Outputs are written as
  `<tool>_<output>` (`build_d_write()`). Config: `get_outputs()`,
  `get_table_outputs()`, `get_output_shape()`; output rows appear in
  `get_schemas_*()` with a `parent` column. No sentinel tables or
  `flat_tidy_names` any more. A fan-out table may omit `columns:`; then it has
  no schema rows and `dispatch_parse()` requires its `parse_<table>()`.
- Schema `type` is only `char`/`int`/`float` (`schema_type_map`). Don't add
  types (e.g. bool): coerce in the tool code instead.

## Key API (`R/`)

| Function                                         | File           | Purpose                                                                                       |
| ---------------------------------------------    | -------------- | ---------------------------------------------------------------------------------             |
| `nemo_write(d, fpfix, format, dbconn, dbtab)`    | `write.R`      | Dispatches to correct writer by format                                                        |
| `nemo_osfx(fpfix, format)`                       | `write.R`      | Constructs output path with right extension                                                   |
| `nemo_out_formats()`                             | `write.R`      | Returns valid format strings: `parquet`, `db`, `tsv`, `csv`, `rds`                            |
| `nemo_metadata(files, pkgs, ...)`                | `metadata.R`   | Assembles run-level metadata as a single-row tibble written to `metadata.parquet`             |
| `nemo_schema_reactable(tools, pkg, ...)`         | `schema_vis.R` | Interactive reactable schema explorer                                                         |
| `nemo_schemavis_data(tools, pkg)`                | `schema_vis.R` | Per-table schema tibble (+ output rows, `parent`); internal, not exported                     |
| `nemo_gha_mermaid(wf_dir, workflows, ...)`       | `gha.R`        | Builds Mermaid CI/CD flowchart from a `.github/workflows` dir                                 |
| `nemo_uml(classes, output_dir, pkg)`             | `uml.R`        | Generates PlantUML SVG from R6 class names                                                    |
| `nemo_enframe(x)`                                | `utils.R`      | Named list of tibbles → `name`/`data` tibble; used for 1-file → N-table fan-out               |
| `nemoverse_wf_dispatch(wf)`                      | `utils.R`      | Workflow name → class: `wigits`, `dragen`, `pcgr`, `sash`, `umccrise`, `interop`, `workflow1` |
| `read_parquet_grep(odir, lf, pattern, first)`    | `utils.R`      | Read the one parquet in `lf` matching `pattern` (used in `@testexamples`)                     |
| `wf_s3sync_patterns(workflow, include, exclude)` | `aws_s3.R`     | Include/exclude tibble for `aws s3 sync`, built from schema `glob` fields                     |
| `schema_glob_check(pkg, fixture_dir)`            | `aws_s3.R`     | Fixture files a `pattern` matches but no `glob` covers (0 rows = consistent)                  |
| `s3sync(src, dest, pats, workflow, dryrun)`      | `aws_s3.R`     | `aws s3 sync` wrapper; `workflow` pulls patterns from `wf_s3sync_patterns()`                  |

## CLI (`R/cli.R`, `inst/cli/nemo.R`)

Built with `argparse` via `nemo_cli(pkg, descr, wf = NULL)`; each child's
`inst/cli/<pkg>.R` is a thin wrapper (see `tidywf/docs/r-pkg/release.md` →
*Child package run surfaces*). Three subcommands:

| Subcommand | Key args                            | What it does                                                   |
| ---------- | --------------------------------    | -------------------------------------------------------------- |
| `list`     | `-d INPUT_DIR -f FORMAT -m MAX`     | Lists parsable files; output as `pretty` or `tsv`              |
| `tidy`     | `-d INPUT_DIR -o OUT_DIR -f FORMAT` | Runs `run()` and writes tidy outputs                           |
| `s3sync`   | `-s S3_SRC -d DEST`                 | `s3sync()` with the workflow's schema-derived include patterns |

All accept `-w WORKFLOW` (omitted when the child CLI fixes `wf`) and `-q`
(quiet). `s3sync` also accepts `--dryrun` and `--show_patterns` (print the
patterns and exit). `tidy` also accepts:

- `--input_id` --- adds an `input_id` column to all output tables
- `--output_id` / `--ulid` --- adds an `output_id` column (mutually exclusive;
  `--ulid` generates one automatically)
- `--prefix_include` --- adds an `input_prefix` column derived from the input
  filename prefix
- `--include`/`--exclude` --- filter tool parsers (comma-separated)
- `--dbname`/`--dbuser` --- required when `--format db`; `--dbhost`/`--dbport`
  optional (driver/env default otherwise, e.g. `PGHOST`); password via the
  driver's env var/file (e.g. `PGPASSWORD`), never an arg. db writes run in one
  transaction

## Logging (`R/log.R`)

`log4r`-based, logger created lazily and rebuilt when the level changes; env
vars are read at call time:

- `NEMO_LOG_ENABLE` --- "FALSE" to disable (default "TRUE")
- `NEMO_LOG_LEVEL` --- "DEBUG", "INFO" (default), "WARN", "ERROR", "FATAL";
  case-insensitive, invalid values warn once and fall back to INFO

Public API: `nemo_log(level, msg, ...)` (sprintf-style), `nemo_log_date()`.

## Testing

See `tidywf/docs/r-pkg/testing.md` for the two-tier convention (manual R6 tests
vs roxytest-generated) and the list of nemo's hand-written test files.

## Dev commands

Full Makefile target list (shared with all child packages):
`tidywf/docs/r-pkg/dev-commands.md`. Run `make fmt` (also run by `make test`)
before committing: local air + panache on changed files, so the pre-commit hooks
have nothing left to reformat.

`devtools::load_all()` (no make equivalent) to load package interactively:

```r
devtools::load_all()

path <- system.file("extdata/tool1", package = "nemo")
wf <- Workflow$new(name = "test_wf", path = path, tools = list(tool1 = Tool1))
wf$run(output_dir = tempdir(), format = "parquet", input_id = "run1")
```
