source("R/dependencies.R")
ensure_project_dependencies()
app_env <- new.env()
source("soil_triangle.R", local = app_env)
source("tests/helpers/uploads.R")

samples <- data.frame(soil = c("001", "NA", "Łąka\nnorth", "001"),
  sand = c(50, 90, 33.3, 50), silt = c(25, 5, 33.3, 25), clay = c(25, 5, 33.4, 25))
path <- tempfile(fileext = ".json")
settings <- app_env$workspace_settings("USDA", FALSE, FALSE, 3L)
app_env$write_workspace(path, samples, settings)
saved <- app_env$read_workspace(path)
stopifnot(isTRUE(all.equal(saved$samples, samples)), identical(saved$settings, settings))
valid <- jsonlite::fromJSON(path, simplifyVector = FALSE)
stopifnot(valid$version == 2L,
  identical(valid$application$version, unname(read.dcf("DESCRIPTION", fields = "Version")[1, 1])),
  identical(valid$application$r_version, as.character(getRversion())),
  identical(saved$application, valid$application))
legacy <- valid
legacy$version <- 1L
legacy$application <- NULL
jsonlite::write_json(legacy, path, auto_unbox = TRUE, null = "null", digits = NA)
old <- app_env$read_workspace(path)
stopifnot(isTRUE(all.equal(old$samples, samples)), identical(old$settings, settings),
  is.null(old$application))
expect_bad <- function(data) {
  jsonlite::write_json(data, path, auto_unbox = TRUE, null = "null", digits = NA)
  error <- tryCatch({ app_env$read_workspace(path); NULL }, error = conditionMessage)
  stopifnot(is.character(error), nzchar(error))
}
bad <- valid
bad$version <- 3
expect_bad(bad)
bad <- valid
bad$application <- NULL
expect_bad(bad)
bad <- valid
bad["application"] <- list(NULL)
expect_bad(bad)
for (field in c("version", "r_version")) {
  for (value in list(1, "", "unknown", "<script>", c("1.0", "2.0"), list(version = "1.0"))) {
    bad <- valid
    bad$application[[field]] <- value
    expect_bad(bad)
  }
}
bad <- valid
names(bad$application) <- c("version", "version")
expect_bad(bad)
bad <- valid
bad$classification_system <- "Unknown system"
expect_bad(bad)
bad <- valid
bad$samples[[1]]$sand <- "50"
expect_bad(bad)
bad <- valid
bad$samples[[1]]$sand <- 49
expect_bad(bad)
bad <- valid
bad$chart$show_labels <- 1
expect_bad(bad)
bad <- valid
bad$chart$selected_row <- 5
expect_bad(bad)
bad$chart$selected_row <- 1.5
expect_bad(bad)
bad <- valid
bad$samples[[1]]$soil <- NULL
expect_bad(bad)
writeLines("{broken", path)
stopifnot(inherits(tryCatch(app_env$read_workspace(path), error = identity), "error"))
app_env$write_workspace(path, samples[FALSE, ], app_env$workspace_settings("New Zealand", TRUE, TRUE))
stopifnot(nrow(app_env$read_workspace(path)$samples) == 0L)

# Download through the server, then restore into another session.
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "USDA", showSampleLabels = FALSE, avoidLabelOverlap = FALSE)
  stopifnot(workspace_dirty())
  change_samples(samples, "Loaded")
  selected_sample(3L)
  session$flushReact()
  file.copy(output$downloadWorkspace, path, overwrite = TRUE)
  stopifnot(!workspace_dirty())
})
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE,
    restoreWorkspace = 0, undoDataBtn = 0)
  original <- samples[1, ]
  change_samples(original, "Original")
  selected_sample(1L)
  previous_revision <- data_revision()
  messages <- list()
  session$sendInputMessage <- function(inputId, message) {
    messages[[inputId]] <<- message
  }
  upload_fixture(session, "workspaceUpload", path)
  stopifnot(identical(soil_data(), original), grepl("4 sample(s)", output$workspacePreview$html, fixed = TRUE))
  session$setInputs(restoreWorkspace = 1)
  stopifnot(isTRUE(all.equal(soil_data(), samples)), selected_sample() == 3L,
    data_revision() == previous_revision + 1L,
    messages$dataset$value == "USDA", identical(messages$showSampleLabels$value, FALSE),
    identical(messages$avoidLabelOverlap$value, FALSE), is.null(pending_workspace()))
  # Mock sessions do not apply the browser's input updates automatically.
  session$setInputs(dataset = "USDA", showSampleLabels = FALSE, avoidLabelOverlap = FALSE)
  stopifnot(!workspace_dirty())
  before <- undo_state()
  writeLines("{broken", path)
  upload_fixture(session, "workspaceUpload", path)
  session$setInputs(restoreWorkspace = 2)
  stopifnot(isTRUE(all.equal(soil_data(), samples)), identical(undo_state(), before),
    nzchar(workspace_error()))
  session$setInputs(undoDataBtn = 1)
  stopifnot(identical(soil_data(), original), selected_sample() == 1L,
    messages$dataset$value == "New Zealand", identical(messages$showSampleLabels$value, TRUE),
    identical(messages$avoidLabelOverlap$value, TRUE))
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE)
  stopifnot(workspace_dirty())
})

# Dirty tracking compares the full saved state, so reversing changes and Undo
# restore cleanliness. Filters and failed saves must not replace the baseline.
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE,
    undoDataBtn = 0, restoreWorkspace = 0)
  stopifnot(!workspace_dirty())
  change_samples(samples, "Loaded")
  stopifnot(workspace_dirty())
  csv <- output$downloadDataBtn
  stopifnot(workspace_dirty(), file.exists(csv))
  file.copy(output$downloadWorkspace, path, overwrite = TRUE)
  stopifnot(!workspace_dirty())
  session$setInputs(sampleSearch = "001", resultsSort = "soil", reviewOnly = TRUE)
  stopifnot(!workspace_dirty())
  session$setInputs(dataset = "USDA", showSampleLabels = FALSE, avoidLabelOverlap = FALSE)
  stopifnot(workspace_dirty())
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE)
  stopifnot(!workspace_dirty())
  selected_sample(1L)
  stopifnot(workspace_dirty())
  selected_sample(NULL)
  stopifnot(!workspace_dirty())
  change_samples(samples[-1, ], "Deleted first sample")
  stopifnot(workspace_dirty())
  session$setInputs(undoDataBtn = 1)
  stopifnot(!workspace_dirty())
  change_samples(samples[-1, ], "Deleted first sample again")
  baseline <- saved_workspace()
  # Simulate a file-write failure through the actual download handler.
  writer <- app_env$write_workspace
  app_env$write_workspace <- function(...) stop("Simulated save failure")
  error <- tryCatch({ output$downloadWorkspace; NULL }, error = conditionMessage)
  app_env$write_workspace <- writer
  stopifnot(is.character(error), length(error) == 1L, grepl("Simulated save failure", error, fixed = TRUE),
    workspace_dirty(), identical(saved_workspace(), baseline))
  session$setInputs(undoDataBtn = 2)
  stopifnot(!workspace_dirty())
  # Restoring and undoing from a clean workspace returns to a clean baseline.
  app_env$write_workspace(path, samples[1, ], app_env$workspace_settings("New Zealand", TRUE, TRUE))
  upload_fixture(session, "workspaceUpload", path)
  session$setInputs(restoreWorkspace = 1)
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE)
  stopifnot(!workspace_dirty())
  session$setInputs(undoDataBtn = 3)
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE)
  stopifnot(!workspace_dirty(), isTRUE(all.equal(soil_data(), samples)))
  session$setInputs(clearDataBtn = 1)
  stopifnot(workspace_dirty())
  session$setInputs(undoDataBtn = 4)
  stopifnot(!workspace_dirty())
})

# Application versions describe the file's origin. Older formats and files
# from different app releases still restore, and new saves record this runtime.
for (version in c(NA_character_, "0.0.0", "99.0.0")) {
  document <- valid
  if (is.na(version)) {
    document <- legacy
  } else {
    document$application <- list(version = version, r_version = "3.6.0")
  }
  jsonlite::write_json(document, path, auto_unbox = TRUE, null = "null", digits = NA)
  shiny::testServer(app_env$server, session = upload_test_session(), {
    session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE,
      restoreWorkspace = 0, undoDataBtn = 0)
    upload_fixture(session, "workspaceUpload", path)
    preview <- output$workspacePreview$html
    if (is.na(version)) {
      stopifnot(grepl("no application version information", preview, fixed = TRUE))
    } else {
      stopifnot(grepl(paste("Soil Texture Triangle", version), preview, fixed = TRUE),
        grepl("different app version", preview, fixed = TRUE),
        grepl(paste("Soil Texture Triangle", app_env$application_version), preview, fixed = TRUE))
    }
    session$setInputs(restoreWorkspace = 1)
    session$setInputs(dataset = "USDA", showSampleLabels = FALSE, avoidLabelOverlap = FALSE)
    stopifnot(!workspace_dirty(), isTRUE(all.equal(soil_data(), samples)), selected_sample() == 3L)
    resaved <- jsonlite::fromJSON(output$downloadWorkspace, simplifyVector = FALSE)
    stopifnot(resaved$version == 2L, identical(resaved$application, valid$application), !workspace_dirty())
    session$setInputs(undoDataBtn = 1)
    session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE)
    stopifnot(!workspace_dirty(), nrow(soil_data()) == 0L, is.null(selected_sample()))
  })
}
unlink(path)
cat("Workspace files: version metadata, legacy restore, validation, undo, unsaved changes and failed-save handling PASS\n")
