test_that("reactable_schema escapes schema text in HTML", {
  skip_if_not_installed("reactable")
  skip_if_not_installed("htmltools")
  d <- nemo_schemavis_data("tool1", pkg = "nemo")
  d$columns[[1]]$description[1] <- "<script>x</script> & y"
  html <- as.character(htmltools::renderTags(reactable_schema(d))$html)
  expect_false(grepl("<script>x</script>", html, fixed = TRUE))
})

test_that("schema_columns_detail marks per-version column presence", {
  skip_if_not_installed("reactable")
  skip_if_not_installed("htmltools")
  d <- nemo_schemavis_data("tool1", pkg = "nemo")
  i <- which(d$tbl == "table1")
  expect_equal(d$versions[[i]], c("v1.2.3", "v4.5.6", "latest"))
  html <- as.character(
    htmltools::renderTags(schema_columns_detail(d$columns[[i]], d$versions[[i]], d$glob[[i]]))$html
  )
  expect_true(grepl("*.tool1.table1.tsv", html, fixed = TRUE))
})

test_that("schema tables number rows in display order", {
  d <- nemo_schemavis_data("tool1", pkg = "nemo")
  main <- htmltools::renderTags(reactable_schema(d))$html
  expect_match(main, "viewIndex + 1", fixed = TRUE)
  i <- which(d$tbl == "table1")
  detail <- htmltools::renderTags(schema_columns_detail(
    d$columns[[i]],
    d$versions[[i]],
    d$ftype[[i]]
  ))$html
  expect_match(detail, "viewIndex + 1", fixed = TRUE)
})

test_that("nemo_schemavis_data takes one pkg per tool", {
  tools <- c("tool1", "nextflow")
  d <- nemo_schemavis_data(tools, pkg = c("nemo", "nemo"))
  expect_equal(unique(d$tool), tools)
  expect_equal(d, nemo_schemavis_data(tools, pkg = "nemo"))
  # each tool is looked up in its own pkg: nextflow is not in stats
  expect_error(nemo_schemavis_data(tools, pkg = c("nemo", "stats")))
})

test_that("nemo_schemavis_data errors on a wrong-length pkg", {
  expect_error(nemo_schemavis_data("tool1", pkg = c("nemo", "nemo")), "must have length 1")
  expect_error(nemo_schemavis_data(c("tool1", "nextflow"), pkg = character()), "must have length 1")
})
