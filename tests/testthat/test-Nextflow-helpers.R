# Internal helpers of R/Nextflow.R. Class-level behaviour is covered by the
# roxytest examples in test-roxytest-testexamples-Nextflow.R.

test_that("nf_exec_report_header reads the failed-run branch of the template", {
  rp <- withr::local_tempfile(fileext = ".html")
  writeLines(
    c(
      '<h1 class="display-3">Nextflow workflow report</h1>',
      '<h2 class="text-muted mb-4"><samp>[sad_run]</samp> <em>(resumed run)</em></h2>',
      '<div class="alert alert-danger mb-4">',
      "<h4>Workflow execution completed unsuccessfully!</h4>",
      "<p>The exit status of the task that caused the workflow execution to fail was: <code>137</code>.</p>",
      "<p>The full error message was:</p>",
      "<pre>Process &quot;FOO&quot; terminated &amp; exited in caf&eacute;</pre>",
      "</div>",
      '<dt class="col-sm-3">CPU-Hours</dt>',
      '<dd class="col-sm-9"><samp>(a few seconds)</samp></dd>',
      '<h2 id="resources">Resource Usage</h2>'
    ),
    rp
  )
  h <- nf_exec_report_header(rp)
  expect_equal(h$run_name, "sad_run")
  expect_equal(h$success, "false")
  expect_equal(h$resumed, "true")
  expect_equal(h$exit_status, "137")
  # entities decoded, non-ASCII included
  expect_equal(h$error_report, 'Process "FOO" terminated & exited in café')
  # "(a few seconds)" is not a number; absent template fields are NA
  expect_true(is.na(h$cpu_hours))
  expect_true(is.na(h$nextflow_version))
})

test_that("nf_exec_report_header fails without a run summary", {
  rp <- withr::local_tempfile(fileext = ".html")
  writeLines("<html><body>no report here</body></html>", rp)
  expect_error(nf_exec_report_header(rp), "Expected one run summary")
})

test_that("nf_duration_ms converts Nextflow durations", {
  expect_equal(
    nf_duration_ms(c("3h 18m 21s", "1d 2h", "4.5s", "850ms", "-", NA)),
    c(11901000, 93600000, 4500, 850, NA, NA)
  )
  expect_error(nf_duration_ms("3 hours"), "Unexpected Nextflow duration")
})

test_that("nf_report_date_to_iso is locale-independent and strict", {
  expect_equal(
    nf_report_date_to_iso(c("05-Jul-2026 04:09:38", NA)),
    c("2026-07-05T04:09:38", NA)
  )
  expect_error(nf_report_date_to_iso("2026-07-05 04:09:38"), "Unexpected Nextflow report date")
})
