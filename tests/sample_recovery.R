# Exercise undo across successful changes, rejected input, and system switches.
source("R/dependencies.R")
ensure_project_dependencies()
app_env <- new.env()
source("soil_triangle.R", local = app_env)
source("tests/helpers/uploads.R")

shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", undoDataBtn = 0)
  session$setInputs(sampleName = "Sample A", sandValue = 50, siltValue = 25,
                    clayValue = 25, addManualDataBtn = 1)
  first <- soil_data()
  stopifnot(nrow(first) == 1L, output$sampleFeedback == "Added Sample A")
  # A second click arriving before the browser clears the name cannot duplicate it.
  session$setInputs(addManualDataBtn = 2)
  stopifnot(identical(first, soil_data()), grepl("already exist", output$sampleFeedback))
  session$setInputs(viewSample = list(row = 1, revision = data_revision()))
  session$setInputs(undoDataBtn = 1)
  stopifnot(nrow(soil_data()) == 0L, is.null(undo_state()), is.null(selected_sample()))
  session$setInputs(addManualDataBtn = 3)
  stopifnot(identical(first, soil_data()))

  upload_fixture(session, "fileUpload", "examples/soil_samples.csv")
  session$setInputs(confirmImportBtn = 1)
  # The existing Sample A is skipped by default.
  stopifnot(nrow(soil_data()) == 3L)
  # Rejected entry must not overwrite the preceding successful operation's undo.
  session$setInputs(sandValue = 49, addManualDataBtn = 4)
  session$setInputs(dataset = "USDA", undoDataBtn = 2)
  stopifnot(identical(first, soil_data()), all(classified_data()$classification_system == "USDA"))

  session$setInputs(clearDataBtn = 1)
  stopifnot(nrow(soil_data()) == 0L)
  session$setInputs(clearDataBtn = 2)
  session$setInputs(undoDataBtn = 3)
  stopifnot(identical(first, soil_data()), is.null(undo_state()))
  session$setInputs(undoDataBtn = 4)
  stopifnot(identical(first, soil_data()))
})
cat("Sample recovery: duplicate clicks, add/import/clear undo, rejected input, and system switching PASS\n")

# Every sample mutation must restore the selection associated with its snapshot.
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", showSampleLabels = TRUE, avoidLabelOverlap = TRUE,
    undoDataBtn = 0, addManualDataBtn = 0, saveSampleBtn = 0, confirmImportBtn = 0,
    csvFormat = "samples", duplicateAction = "keep")
  original <- data.frame(soil = c("Same", "Same", "Boundary"),
    sand = c(50, 90, 20), silt = c(25, 5, 20), clay = c(25, 5, 60))
  change_samples(original, "Initial")
  session$setInputs(viewSample = list(row = 2, revision = data_revision()))
  saved <- output$downloadWorkspace
  stopifnot(file.exists(saved), !workspace_dirty())
  csv <- tempfile(fileext = ".csv")
  write.csv(data.frame(soil = "Imported", sand = 40, silt = 30, clay = 30), csv, row.names = FALSE)
  actions <- list(
    add = function() session$setInputs(sampleName = "Added", sandValue = 40, siltValue = 30,
      clayValue = 30, addManualDataBtn = 1),
    edit = function() {
      session$setInputs(editSample = list(row = 2, revision = data_revision()))
      session$setInputs(editSampleName = "Edited", editSand = 80, editSilt = 10,
        editClay = 10, saveSampleBtn = 1)
    },
    delete_earlier = function() session$setInputs(deleteSample = list(row = 1, revision = data_revision())),
    delete_selected = function() session$setInputs(deleteSample = list(row = 2, revision = data_revision())),
    clear = function() session$setInputs(clearDataBtn = 1),
    append = function() {
      upload_fixture(session, "fileUpload", csv)
      session$setInputs(importAction = "append", confirmImportBtn = 1)
    },
    replace = function() {
      upload_fixture(session, "fileUpload", csv)
      session$setInputs(importAction = "replace", confirmImportBtn = 2)
    }
  )
  for (i in seq_along(actions)) {
    revision <- data_revision()
    actions[[i]]()
    stopifnot(is.null(selected_sample()), workspace_dirty(), data_revision() == revision + 1L)
    # A highlight chosen after the mutation must not replace the saved selection.
    if (nrow(soil_data())) session$setInputs(viewSample = list(row = 1, revision = data_revision()))
    session$setInputs(undoDataBtn = i)
    stopifnot(identical(soil_data(), original), identical(selected_sample(), 2L),
      !workspace_dirty(), is.null(undo_state()), data_revision() == revision + 2L,
      grepl("sand 90%", output$plotSelection$html, fixed = TRUE))
    session$setInputs(viewSample = list(row = 1, revision = revision))
    stopifnot(identical(selected_sample(), 2L))
  }
  # Saving the changed dataset establishes a new baseline that Undo must respect.
  session$setInputs(sampleName = "Saved addition", addManualDataBtn = 2)
  saved <- output$downloadWorkspace
  stopifnot(file.exists(saved), !workspace_dirty())
  session$setInputs(dataset = "USDA", showSampleLabels = FALSE, undoDataBtn = length(actions) + 1L)
  stopifnot(identical(soil_data(), original), identical(selected_sample(), 2L), workspace_dirty(),
    input$dataset == "USDA", identical(input$showSampleLabels, FALSE))
  unlink(csv)
})
cat("Sample undo: highlighted row, saved baseline, all mutation paths and stale clicks PASS\n")
