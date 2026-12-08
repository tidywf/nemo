#' @title Nextflow Object
#'
#' @description
#' Parses and tidies the run reports a Nextflow pipeline writes to its
#' `pipeline_info/` directory (nf-core layout): the execution report HTML
#' (task trace, per-process resource summary and the run summary at the top of
#' the page), the parameters file and the tool version file.
#'
#' The tables are run-scoped (no sample ID in the file names), so they are
#' written as `nextflow_<table>`, with `_2`, `_3`, ... suffixes when the input
#' directory holds several runs.
#'
#' @examples
#' cls <- Nextflow
#' tool <- "nextflow"
#' indir <- system.file("extdata", tool, "oa_dna_v2.3.0", package = "nemo")
#' odir <- tempfile()
#' id <- paste0(tool, "_run1")
#' obj <- cls$new(indir)
#' obj$run(output_dir = odir, format = "parquet", input_id = id)
#' (lf <- sort(list.files(odir, pattern = paste0(tool, "_.*parquet"))))
#' tr <- nemo::read_parquet_grep(odir, lf, "nextflow_trace")
#' sm <- nemo::read_parquet_grep(odir, lf, "nextflow_summary")
#' pr <- nemo::read_parquet_grep(odir, lf, "nextflow_params")
#' sv <- nemo::read_parquet_grep(odir, lf, "nextflow_versions")
#' rn <- nemo::read_parquet_grep(odir, lf, "nextflow_run")
#'
#' # several runs in one directory: older oncoanalyser layouts
#' indir_all <- system.file("extdata", tool, package = "nemo")
#' obj_all <- cls$new(indir_all)$tidy()
#' (tbls_all <- obj_all$get_tbls())
#' @testexamples
#' expect_equal(lf, c(
#'   "nextflow_params.parquet", "nextflow_run.parquet", "nextflow_summary.parquet",
#'   "nextflow_trace.parquet", "nextflow_versions.parquet"
#' ))
#' # trace: raw numbers, timestamps as ISO 8601, failed attempts kept
#' expect_equal(nrow(tr), 10)
#' expect_equal(sum(tr$status == "FAILED"), 2)
#' expect_true(all(is.na(tr$peak_rss[tr$status == "FAILED"])))
#' expect_true(all(nchar(tr$submit) == 24 & endsWith(tr$submit, "Z")))
#' expect_false(anyNA(as.POSIXct(tr$submit, format = "%Y-%m-%dT%H:%M:%OSZ", tz = "UTC")))
#' expect_false(any(c("script", "env") %in% names(tr)))
#' # Nextflow's \' escape (invalid JSON) is read as '
#' rp <- list.files(indir, pattern = "execution-report", recursive = TRUE, full.names = TRUE)
#' scripts <- purrr::map_chr(obj$parse_report(rp)$trace[[1]], "script")
#' expect_true(any(grepl("'", scripts)))
#' bslash_quote <- paste0(intToUtf8(92), "'")
#' expect_false(any(grepl(bslash_quote, scripts, fixed = TRUE)))
#' # summary: one row per process and metric
#' expect_setequal(unique(sm$metric), c(
#'   "cpu", "mem", "vmem", "time", "reads", "writes", "cpu_usage", "mem_usage", "time_usage"
#' ))
#' expect_equal(anyDuplicated(sm[c("process", "metric")]), 0)
#' # run: one row from the report's summary section; durations in ms
#' expect_equal(nrow(rn), 1)
#' expect_equal(rn$duration, ((6 * 60 + 41) * 60 + 22) * 1000)
#' expect_equal(rn$cpu_hours_failed_pct, 2.6)
#' expect_equal(rn$task_retries, 2L)
#' expect_false(is.na(as.POSIXct(rn$start, format = "%Y-%m-%dT%H:%M:%S", tz = "UTC")))
#' # params: flattened, long
#' expect_named(pr, c("input_id", "param", "value", "type"))
#' expect_equal(pr$value[pr$param == "max_fastq_records"], "10000000")
#' expect_equal(pr$type[pr$param == "processes_include"], "null")
#' expect_true("genomes.GRCh38_umccr.fasta" %in% pr$param)
#' # versions: text, not numbers
#' expect_named(sv, c("input_id", "process", "tool", "version"))
#' expect_equal(sv$version[sv$tool == "nf-core/oncoanalyser"], "v2.3.0")
#' expect_equal(sv$version[sv$process == "AMBER"], "4.2")
#' # older layouts: null versions, boolean processes_manual
#' d_all <- tbls_all |>
#'   dplyr::select("path", "parser", "tidy") |>
#'   tidyr::unnest("tidy")
#' get_all <- function(case, nm) {
#'   d_all |>
#'     dplyr::filter(grepl(case, .data$path), .data$name == nm) |>
#'     dplyr::pull("data") |>
#'     purrr::pluck(1)
#' }
#' sv22 <- get_all("oa_dna_v2.2.0", "versions")
#' expect_true(is.na(sv22$version[sv22$tool == "cider"]))
#' expect_equal(sv22$tool[sv22$process == "COBALT"], "cobalt_run")
#' pr20 <- get_all("oa_rna_v2.0.0", "params")
#' expect_equal(pr20$value[pr20$param == "processes_manual"], "false")
#' expect_equal(pr20$type[pr20$param == "processes_manual"], "boolean")
#' expect_equal(nrow(get_all("oa_rna_v2.0.0", "trace")), 5)
#' # oncoanalyser >= 3.0.0: timestamped report, nf_core_*_software_mqc_versions.yml
#' sv30 <- get_all("oa_wgts_v3.0.0", "versions")
#' expect_equal(sv30$version[sv30$tool == "nf-core/oncoanalyser"], "v3.0.0-g7c74c87")
#' expect_equal(sv30$version[sv30$process == "COBALT" & sv30$tool == "cobalt"], "3.0")
#' tr30 <- get_all("oa_wgts_v3.0.0", "trace")
#' expect_equal(sum(tr30$status == "FAILED"), 1)
#' # optional report fields: manifest/repository only on newer runs
#' rn30 <- get_all("oa_wgts_v3.0.0", "run")
#' expect_equal(rn30$workflow_name, "nf-core/oncoanalyser")
#' expect_equal(rn30$commit_id, "7c74c87a43749952b38c9a18915947570f0595a0")
#' expect_true(is.na(rn$workflow_name))
#' # Nextflow 24.10: no retries count, older tooltip wording (counts read by bar colour)
#' rn20 <- get_all("oa_rna_v2.0.0", "run")
#' expect_true(is.na(rn20$task_retries))
#' expect_equal(rn20$tasks_succeeded, 5L)
#' # run-scoped prefixes
#' expect_setequal(obj_all$list_files()$prefix, c("", "_2", "_3", "_4"))
#' @export
Nextflow <- R6::R6Class(
  "Nextflow",
  cloneable = FALSE,
  inherit = Tool,
  public = list(
    #' @description Create a new Nextflow object.
    #' @param path (`character(1)`)\cr
    #' Output directory of the pipeline (or its `pipeline_info/`). If
    #' `files_tbl` is supplied, this is ignored.
    #' @param files_tbl (`tibble(n)`)\cr
    #' Tibble of files from [list_files_dir()].
    #' @param name (`character(1)`)\cr
    #' Tool name, i.e. the schema directory under `inst/config/tools/`.
    #' Overridden by subclasses.
    #' @param pkg (`character(1)`)\cr
    #' Package holding the schema. Overridden by subclasses.
    #' @return (`R6::R6Class()`)\cr
    #' R6 object.
    initialize = function(path = NULL, files_tbl = NULL, name = "nextflow", pkg = "nemo") {
      super$initialize(name = name, pkg = pkg, path = path, files_tbl = files_tbl)
    },
    #' @description Parse the execution report HTML: extracts the embedded
    #' `window.data` JSON.
    #' @param x (`character(1)`)\cr
    #' Path to file.
    #' @return (`tibble()`)\cr
    #' One-row tibble with list columns `trace` and `summary` holding the raw
    #' records, and `run` holding the run summary fields as raw text.
    parse_report = function(x) {
      d <- nf_exec_report_data(x)
      tibble::tibble(
        trace = list(d[["trace"]]),
        summary = list(d[["summary"]]),
        run = list(nf_exec_report_header(x))
      ) |>
        set_tbl_version_attr("latest")
    },
    #' @description Tidy the execution report into the `trace`, `summary` and
    #' `run` outputs.
    #' @param x (`character(1)` or `tibble()`)\cr
    #' Path to file or already parsed tibble.
    #' @return (`tibble()`)\cr
    #' Tidy data in enframed tibble.
    tidy_report = function(x) {
      if (!tibble::is_tibble(x)) {
        x <- self$parse_report(x)
      }
      list(
        trace = private$tidy_trace_records(x[["trace"]][[1]]),
        summary = private$tidy_summary_records(x[["summary"]][[1]]),
        run = private$tidy_run_header(x[["run"]][[1]])
      ) |>
        purrr::map(\(d) set_tbl_version_attr(d, "latest")) |>
        nemo_enframe()
    },
    #' @description Parse `params_<timestamp>.json`.
    #' @param x (`character(1)`)\cr
    #' Path to file.
    #' @return (`tibble()`)\cr
    #' Tibble with columns `param`, `value` and `type`.
    parse_params = function(x) {
      jsonlite::read_json(x, simplifyVector = FALSE) |>
        nf_flatten_json() |>
        set_tbl_version_attr("latest")
    },
    #' @description Parse `software_versions.yml` (or
    #' `nf_core_<pipeline>_software_mqc_versions.yml`).
    #' @param x (`character(1)`)\cr
    #' Path to file.
    #' @return (`tibble()`)\cr
    #' Tibble with columns `process`, `tool` and `version`.
    parse_versions = function(x) {
      # keep scalars as text: the default handlers turn version 2.10 into 2.1
      keep <- c("int", "float#fix", "float#exp", "float#base60", "int#hex", "int#oct")
      keep <- c(keep, "int#base60", "bool#yes", "bool#no", "float#inf", "float#neginf", "float#nan")
      y <- yaml::read_yaml(x, handlers = rlang::set_names(rep(list(identity), length(keep)), keep))
      as_chr <- function(v) if (is.null(v)) NA_character_ else as.character(v)
      d <- purrr::imap(y, \(tools, process) {
        # nf-core writes process -> tool -> version; a bare tool -> version
        # entry is read as its own process
        if (!is.list(tools)) {
          tools <- rlang::set_names(list(tools), process)
        }
        tibble::tibble(
          process = process,
          tool = names(tools),
          version = unname(purrr::map_chr(tools, as_chr))
        )
      }) |>
        purrr::list_rbind()
      if (nrow(d) == 0) {
        d <- tibble::tibble(process = character(), tool = character(), version = character())
      }
      set_tbl_version_attr(d, "latest")
    }
  ),
  private = list(
    # The files carry no sample ID: write them as <tool>_<table>[_N].
    refine_files = function(files) {
      dplyr::mutate(files, prefix = "")
    },
    # Trace records (list of named lists of strings) -> tibble typed by the
    # `trace` schema. Absent fields and Nextflow's "-" become NA.
    tidy_trace_records = function(recs) {
      schema <- self$config$get_schema_tidy("trace", version = "latest")
      timestamps <- c("submit", "start", "complete")
      cols <- purrr::map2(schema[["field"]], schema[["type"]], \(field, type) {
        key <- sub("^pct_", "%", field)
        v <- purrr::map_chr(recs, \(r) nf_scalar_chr(r[[key]]))
        v[v %in% "-"] <- NA_character_
        if (field %in% timestamps) {
          return(nf_epoch_ms_to_iso(nf_as_num(v, field)))
        }
        switch(type, i = as.integer(nf_as_num(v, field)), d = nf_as_num(v, field), c = v)
      })
      tibble::as_tibble(rlang::set_names(cols, schema[["field"]]))
    },
    # Summary records (one per process, one entry per metric) -> long tibble.
    tidy_summary_records = function(recs) {
      stats <- c("mean", "min", "q1", "q2", "q3", "max")
      labels <- c("minLabel", "q1Label", "q2Label", "q3Label", "maxLabel")
      rows <- purrr::map(recs, \(r) {
        metrics <- r[setdiff(names(r), "process")] |> purrr::compact()
        purrr::imap(metrics, \(m, metric) {
          num <- purrr::map_chr(stats, \(s) nf_scalar_chr(m[[s]]))
          lab <- purrr::map_chr(labels, \(s) nf_scalar_chr(m[[s]]))
          tibble::tibble(
            process = nf_scalar_chr(r[["process"]]),
            metric = nf_snake_case(metric),
            !!!rlang::set_names(as.list(nf_as_num(num, metric)), stats),
            !!!rlang::set_names(
              as.list(lab),
              c("min_label", "q1_label", "q2_label", "q3_label", "max_label")
            )
          )
        }) |>
          purrr::list_rbind()
      }) |>
        purrr::list_rbind()
      schema <- self$config$get_schema_tidy("summary", version = "latest")
      if (nrow(rows) == 0) {
        rows <- empty_tbl(schema[["field"]], readr::cols(.default = "c")) |>
          dplyr::mutate(dplyr::across(dplyr::all_of(stats), as.numeric))
      }
      rows
    },
    # Run summary (named list of raw text) -> one-row tibble typed by the `run`
    # schema: report dates to ISO 8601, durations to ms.
    tidy_run_header = function(h) {
      schema <- self$config$get_schema_tidy("run", version = "latest")
      cols <- purrr::map2(schema[["field"]], schema[["type"]], \(field, type) {
        v <- h[[field]] %||% NA_character_
        if (field %in% c("start", "complete")) {
          return(nf_report_date_to_iso(v))
        }
        if (field == "duration") {
          return(nf_duration_ms(v))
        }
        switch(type, i = as.integer(nf_as_num(v, field)), d = nf_as_num(v, field), c = v)
      })
      tibble::as_tibble(rlang::set_names(cols, schema[["field"]]))
    }
  )
)

#' Read the Data Embedded in a Nextflow Execution Report
#'
#' The execution report HTML carries its data as a JavaScript assignment,
#' `window.data = {"trace": [...], "summary": [...]};`, just before the closing
#' `</script>`. That is JavaScript, not JSON: Nextflow escapes `'` as `\'`,
#' which JSON rejects, so unknown escapes are reduced to the character they
#' escape (JavaScript semantics) before parsing.
#'
#' @param x (`character(1)`)\cr
#' Path to `execution_report*.html`.
#' @return (`list()`)\cr
#' The parsed data, with elements `trace` and `summary`.
#' @keywords internal
nf_exec_report_data <- function(x) {
  l <- readr::read_lines(x)
  i <- grep("^\\s*window\\.data\\s*=\\s*\\{", l)
  if (length(i) != 1) {
    nemo_stop(glue("Expected one 'window.data = {{' assignment in {x}, found {length(i)}."))
  }
  end <- which(grepl("</script>", l) & seq_along(l) > i)
  if (length(end) == 0) {
    nemo_stop(glue("No closing </script> after the report data in {x}."))
  }
  s <- paste(l[i:(end[1] - 1)], collapse = "\n")
  s <- sub("^\\s*window\\.data\\s*=\\s*", "", s)
  s <- sub(";\\s*$", "", s)
  # keep \\ pairs and valid JSON escapes, drop the backslash of any other
  s <- gsub('\\\\\\\\(*SKIP)(*FAIL)|\\\\(?=[^"\\\\/bfnrtu])', "", s, perl = TRUE)
  d <- jsonlite::parse_json(s, simplifyVector = FALSE)
  missing <- setdiff(c("trace", "summary"), names(d))
  if (length(missing) > 0) {
    nemo_stop(glue("Report data in {x} lacks: {glue::glue_collapse(missing, sep = ', ')}."))
  }
  d
}

#' Read the Run Summary of a Nextflow Execution Report
#'
#' The top of the execution report (Nextflow's `ReportTemplate.html`, from the
#' `<h1>` to the Resource Usage section) is rendered HTML, not data: run name,
#' status, run times, task counts, command line, CPU-hours, directories,
#' manifest fields and Nextflow version. That section alone is parsed with
#' xml2 and each field is found by XPath (entities such as `&eacute;`, which
#' Nextflow writes for the command line and error message, are decoded).
#' Fields the template only writes on some runs (manifest, repository,
#' container, Wave/Fusion, error message) are `NA` when absent.
#'
#' @param x (`character(1)`)\cr
#' Path to `execution_report*.html`.
#' @return (`list()`)\cr
#' Named list of `character(1)`, raw text as the report shows it (dates as
#' `dd-MMM-yyyy HH:mm:ss`, duration as e.g. `3h 18m 21s`), keyed by the `run`
#' output's column names.
#' @keywords internal
nf_exec_report_header <- function(x) {
  l <- readr::read_lines(x)
  i <- grep('<h1 class="display-3">', l, fixed = TRUE)
  j <- grep('id="resources"', l, fixed = TRUE)
  if (length(i) != 1 || length(j) == 0 || j[1] <= i) {
    nemo_stop(glue("Expected one run summary before 'Resource Usage' in {x}."))
  }
  # parse only the summary section, not the 3 MB of inline JS around it
  doc <- xml2::read_html(paste(l[i:(j[1] - 1)], collapse = "\n"))
  # decoded, trimmed text of the nodes at xp; "", "-" and "null" dropped
  node_text <- function(xp, from = doc) {
    v <- xml2::xml_text(xml2::xml_find_all(from, xp), trim = TRUE)
    v[!v %in% c("", "-", "null")]
  }
  one <- function(xp, from = doc) node_text(xp, from)[1]
  # the <dd> after the <dt> with this label
  dd <- function(label) {
    xml2::xml_find_first(doc, glue("//dt[normalize-space()='{label}']/following-sibling::dd[1]"))
  }
  txt <- function(label) one(".", dd(label))
  # capture group n of pat in v, NA if no match
  rx <- function(pat, v, n = 1) {
    m <- regmatches(v, regexec(pat, v, perl = TRUE))[[1]]
    if (length(m) < n + 1) NA_character_ else m[n + 1]
  }
  # task count from a progress bar's tooltip ("34 tasks succeeded")
  bar <- function(bg) {
    node <- xml2::xml_find_first(doc, glue("//div[contains(@class,'progress-bar bg-{bg}')]"))
    rx("^([0-9]+) ", xml2::xml_attr(node, "title"))
  }
  alert_danger <- "//div[contains(@class,'alert-danger')]"
  failed <- length(xml2::xml_find_all(doc, alert_danger)) > 0
  run_h2 <- "//h2[contains(@class,'text-muted')]"
  repo <- node_text("code", dd("Workflow repository"))
  fusion <- node_text("samp", dd("Fusion enabled"))
  nfv <- txt("Nextflow version")
  nfv_rx <- "^version (\\S+), build (\\S+) \\((.*)\\)$"
  cpu <- txt("CPU-Hours")
  list(
    run_name = rx("^\\[(.*)\\]$", one(glue("{run_h2}/samp"))),
    session_id = txt("Workflow session"),
    success = if (failed) "false" else "true",
    resumed = if (length(xml2::xml_find_all(doc, glue("{run_h2}/em"))) > 0) "true" else "false",
    # null (dropped -> NA) when the run failed before any task did
    exit_status = if (failed) one(glue("{alert_danger}/p/code")) else NA_character_,
    error_report = if (failed) one(glue("{alert_danger}/pre")) else NA_character_,
    start = one("//span[@id='workflow_start']"),
    complete = one("//span[@id='workflow_complete']"),
    duration = one("//dd[span[@id='workflow_start']]/strong"),
    tasks_succeeded = bar("success"),
    tasks_cached = bar("secondary"),
    tasks_ignored = bar("warning"),
    tasks_failed = bar("danger"),
    task_retries = rx(
      "([0-9]+) retries\\)",
      one("//div[contains(@class,'progress-bar bg-danger')]")
    ),
    cpu_hours = rx("^([0-9.]+)", cpu),
    cpu_hours_failed_pct = rx("\\(([0-9.]+)% failed\\)", cpu),
    command = one("//pre[contains(@class,'nfcommand')]"),
    launch_dir = txt("Launch directory"),
    work_dir = txt("Work directory"),
    project_dir = txt("Project directory"),
    script_name = txt("Script name"),
    script_id = txt("Script ID"),
    workflow_name = txt("Workflow name"),
    workflow_version = txt("Workflow version"),
    workflow_description = txt("Workflow description"),
    workflow_author = txt("Workflow author"),
    workflow_homepage = txt("Workflow home page"),
    workflow_doi = txt("Workflow DOI"),
    repository = repo[1],
    revision = repo[2],
    commit_id = repo[3],
    profile = txt("Workflow profile"),
    container = txt("Workflow container"),
    container_engine = txt("Container engine"),
    wave_enabled = txt("Wave enabled"),
    fusion_enabled = fusion[1],
    fusion_version = fusion[2],
    nextflow_version = rx(nfv_rx, nfv, 1),
    nextflow_build = rx(nfv_rx, nfv, 2),
    nextflow_timestamp = rx(nfv_rx, nfv, 3)
  )
}

# Report date (`dd-MMM-yyyy HH:mm:ss`, head-node local time, English month
# names) -> ISO 8601 without a zone, e.g. 2026-07-05T04:09:38. Parsed by hand
# so the month names don't depend on the R session's locale.
nf_report_date_to_iso <- function(v) {
  rx <- "^(\\d{2})-([A-Za-z]{3})-(\\d{4}) (\\d{2}:\\d{2}:\\d{2})$"
  ok <- !is.na(v) & grepl(rx, v)
  if (any(!is.na(v) & !ok)) {
    nemo_stop(glue(
      "Unexpected Nextflow report date(s): {glue::glue_collapse(v[!is.na(v) & !ok], sep = ', ')}."
    ))
  }
  out <- rep(NA_character_, length(v))
  m <- regmatches(v[ok], regexec(rx, v[ok]))
  out[ok] <- purrr::map_chr(m, \(p) {
    sprintf("%s-%02d-%sT%s", p[4], match(tolower(p[3]), tolower(month.abb)), p[2], p[5])
  })
  out
}

# Nextflow duration text (`3h 18m 21s`, `1d 2h`, `4.5s`, `850ms`) -> ms.
nf_duration_ms <- function(v) {
  rx <- "([0-9.]+)\\s*(ms|d|h|m|s)"
  mult <- c(ms = 1, s = 1e3, m = 6e4, h = 3.6e6, d = 8.64e7)
  purrr::map_dbl(v, \(x) {
    if (is.na(x) || x == "-") {
      return(NA_real_)
    }
    if (nzchar(trimws(gsub(rx, "", x, perl = TRUE)))) {
      nemo_stop(glue("Unexpected Nextflow duration: {x}."))
    }
    p <- regmatches(x, gregexpr(rx, x, perl = TRUE))[[1]]
    sum(as.numeric(sub(rx, "\\1", p, perl = TRUE)) * mult[sub(rx, "\\2", p, perl = TRUE)])
  })
}

#' Flatten Parsed JSON to Parameter Rows
#'
#' @param x (`list()`)\cr
#' JSON object parsed with `simplifyVector = FALSE`.
#' @param prefix (`character(1)`)\cr
#' Dotted path of `x` (for recursion).
#' @return (`tibble()`)\cr
#' Columns `param`, `value`, `type`. Objects recurse into dotted paths;
#' arrays are kept whole, as JSON text.
#' @keywords internal
nf_flatten_json <- function(x, prefix = NULL) {
  empty <- tibble::tibble(param = character(), value = character(), type = character())
  rows <- purrr::imap(x, \(v, k) {
    key <- if (is.null(prefix)) k else paste(prefix, k, sep = ".")
    if (is.list(v) && !is.null(names(v))) {
      return(nf_flatten_json(v, key))
    }
    type <- if (is.null(v)) {
      "null"
    } else if (is.list(v)) {
      "array"
    } else if (is.logical(v)) {
      "boolean"
    } else if (is.numeric(v)) {
      "number"
    } else {
      "string"
    }
    value <- switch(
      type,
      null = NA_character_,
      string = v,
      as.character(jsonlite::toJSON(v, auto_unbox = TRUE, digits = NA))
    )
    tibble::tibble(param = key, value = value, type = type)
  })
  purrr::list_rbind(c(list(empty), unname(rows)))
}

# One JSON value as a string: NULL -> NA.
nf_scalar_chr <- function(v) {
  if (is.null(v)) NA_character_ else as.character(v)
}

# Text to number, failing loud on anything that isn't a number or NA.
nf_as_num <- function(v, field) {
  y <- suppressWarnings(as.numeric(v))
  bad <- !is.na(v) & is.na(y)
  if (any(bad)) {
    nemo_stop(glue(
      "Non-numeric value(s) in Nextflow field '{field}': ",
      "{glue::glue_collapse(unique(v[bad]), sep = ', ')}."
    ))
  }
  y
}

# Epoch milliseconds -> ISO 8601 UTC with milliseconds (whole seconds and
# milliseconds formatted apart: %OS3 truncates float seconds, 0.361 -> .360).
nf_epoch_ms_to_iso <- function(ms) {
  ms <- round(ms)
  secs <- format(as.POSIXct(ms %/% 1000, origin = "1970-01-01", tz = "UTC"), "%Y-%m-%dT%H:%M:%S")
  out <- sprintf("%s.%03dZ", secs, as.integer(ms %% 1000))
  out[is.na(ms)] <- NA_character_
  out
}

# cpuUsage -> cpu_usage
nf_snake_case <- function(x) {
  tolower(gsub("([a-z0-9])([A-Z])", "\\1_\\2", x))
}
