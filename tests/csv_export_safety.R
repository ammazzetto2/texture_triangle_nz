source("R/dependencies.R")
ensure_project_dependencies()
app_env <- new.env()
source("soil_triangle.R", local = app_env)
source("tests/helpers/uploads.R")

read_text_csv <- function(path) {
  read.csv(path, check.names = FALSE, colClasses = "character", na.strings = character())
}
risky <- c("=1+1", "+1+1", "-1+1", "@SUM(1,1)", " =1+1", "\t=1+1",
  "\r=1+1", "\n=1+1", "\tlabel", "\rlabel", "\nlabel", "'=1+1", "''+1+1",
  "\uFF1D1+1", "\uFF0B1+1", "\uFF0D1+1", "\uFF20SUM(1,1)", "\u00A0=1+1", "\uFEFF=1+1",
  '=SUM(1,2)&"quoted"', '=1+1";,=1+1', "=1+1\nsecond line")
expected <- ifelse(startsWith(risky, "\t"), risky, paste0("\t", risky))
# R's CSV reader normalizes carriage returns inside quoted fields to newlines.
expected_read <- gsub("\r", "\n", expected, fixed = TRUE)
ordinary <- c("001", "NA", "Sample A", "A-B", "A+B", "a@b", "O'Brien", "'Quoted name",
  'Paddock, "north"', "Łąka\nnorth", 'field",=1+1')
fixture <- data.frame(text = c(risky, ordinary, NA_character_),
  number = rep(33.4, length(risky) + length(ordinary) + 1L), stringsAsFactors = FALSE)
original <- fixture
path <- tempfile(fileext = ".csv")
app_env$write_spreadsheet_csv(fixture, path)
exported <- read_text_csv(path)
contents <- rawToChar(readBin(path, "raw", n = file.info(path)$size))
stopifnot(identical(exported$text, c(expected_read, ordinary, "NA")),
  identical(as.numeric(exported$number), fixture$number), identical(fixture, original),
  grepl('"\t\r=1+1"', contents, fixed = TRUE),
  any(grepl('"\t=1+1"', readLines(path), fixed = TRUE)),
  any(grepl('"\t=SUM(1,2)&""quoted"""', readLines(path), fixed = TRUE)))
# Exporting an already protected field must not accumulate tabs.
app_env$write_spreadsheet_csv(exported, path)
stopifnot(identical(read_text_csv(path), exported))
factors <- data.frame(value = factor(c("=1+1", "ordinary", NA)), number = c(-1, 0, 1.5))
names(factors)[1] <- "=1+1"
app_env$write_spreadsheet_csv(factors, path)
exported <- read_text_csv(path)
stopifnot(names(exported)[1] == "\t=1+1", identical(exported[[1]], c("\t=1+1", "ordinary", "NA")),
  identical(as.numeric(exported$number), factors$number))

# Downloads protect names while the session and all supported import paths keep
# the original text, including names that genuinely begin with an apostrophe.
sample_names <- unique(trimws(c(risky, ordinary)))
samples <- data.frame(soil = sample_names, sand = 50, silt = 25, clay = 25)
saved <- tempfile(fileext = ".csv")
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", csvFormat = "results",
    confirmImportBtn = 0, importAction = "replace", duplicateAction = "keep")
  change_samples(samples, "Export fixture")
  previous <- undo_state()
  session$flushReact()
  file.copy(output$downloadDataBtn, saved)
  stopifnot(identical(soil_data(), samples), identical(undo_state(), previous),
    identical(read_text_csv(saved)$soil[1], "\t=1+1"),
    isTRUE(all.equal(app_env$read_soil_csv(saved, "results"), samples)))
  workspace <- app_env$read_workspace(output$downloadWorkspace)
  stopifnot(identical(workspace$samples, samples))
  for (format in c("results", "samples")) {
    session$setInputs(csvFormat = format)
    upload_fixture(session, "fileUpload", saved)
    stopifnot(nrow(upload_inspection()$issues) == 0L,
      identical(upload_inspection()$samples, samples))
  }
  session$setInputs(confirmImportBtn = 1)
  stopifnot(identical(soil_data(), samples))
  file.copy(output$downloadDataBtn, path, overwrite = TRUE)
  stopifnot(identical(read_text_csv(saved), read_text_csv(path)))

  # Invalid percentage values appear in a downloadable error report too.
  invalid <- data.frame(soil = paste("Bad", seq_along(risky)), sand = risky, silt = 25, clay = 25)
  write.csv(invalid, path, row.names = FALSE)
  upload_fixture(session, "fileUpload", path)
  issues <- upload_inspection()$issues
  stopifnot(nrow(issues) == length(risky),
    identical(issues$value, gsub("\r", "\n", risky, fixed = TRUE)))
  report <- read_text_csv(output$downloadUploadErrors)
  stopifnot(identical(report$value, expected_read), identical(report$field, issues$field),
    identical(as.integer(report$row), issues$row), identical(soil_data(), samples))
})
unlink(c(path, saved))
cat("CSV export safety: formula prefixes, quoting, reports, names, numeric values and round trips PASS\n")
