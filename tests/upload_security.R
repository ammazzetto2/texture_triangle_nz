source("R/dependencies.R")
ensure_project_dependencies()
app_env <- new.env()
source("soil_triangle.R", local = app_env)
source("tests/helpers/uploads.R")

expect_error <- function(expr, pattern) {
  message <- tryCatch({ force(expr); NULL }, error = conditionMessage)
  stopifnot(is.character(message), grepl(pattern, message, fixed = TRUE))
}
rejection <- "Choose a file uploaded in this session using Browse."
csv <- tempfile(fileext = ".csv")
json <- tempfile(fileext = ".json")
samples <- data.frame(soil = "Uploaded", sand = 50, silt = 25, clay = 25)
write.csv(samples, csv, row.names = FALSE)
app_env$write_workspace(json, samples, app_env$workspace_settings("New Zealand", TRUE, TRUE))

local({
  first <- upload_test_session()
  second <- upload_test_session()
  on.exit({ first$close(); second$close() })
  first_path <- app_env$register_session_uploads(first)
  second_path <- app_env$register_session_uploads(second)
  stopifnot(bindingIsLocked("@uploadEnd", first), bindingIsLocked("@uploadEnd", second))
  forged <- data.frame(name = basename(csv), size = file.info(csv)$size,
    type = "application/octet-stream", datapath = csv)
  expect_error(first_path(forged, "fileUpload"), rejection)
  uploaded <- upload_fixture(first, "fileUpload", csv)
  stopifnot(identical(first_path(uploaded, "fileUpload"), uploaded$datapath[[1]]),
    !identical(uploaded$datapath[[1]], csv))
  expect_error(first_path(uploaded, "workspaceUpload"), rejection)
  expect_error(second_path(uploaded, "fileUpload"), rejection)
  other <- upload_fixture(second, "fileUpload", csv)
  expect_error(first_path(other, "fileUpload"), rejection)
  # Neither an unknown job nor a job from another session can register a path.
  expect_error(first$`@uploadEnd`("unknown-job", "fileUpload"), "")
  job <- second$`@uploadInit`(list(list(name = "pending.csv", size = 0, type = "text/csv")))
  expect_error(first$`@uploadEnd`(job$jobId, "fileUpload"), "")
  incomplete <- first$`@uploadInit`(list(list(name = "pending.csv", size = 1, type = "text/csv")))
  expect_error(first$`@uploadEnd`(incomplete$jobId, "fileUpload"), "")
  stopifnot(identical(first_path(uploaded, "fileUpload"), uploaded$datapath[[1]]))

  for (value in list(NULL, list(datapath = csv), as.list(uploaded), uploaded[FALSE, ],
                    rbind(uploaded, uploaded))) {
    expect_error(first_path(value, "fileUpload"), rejection)
  }
  for (path in c(csv, "../server-only.csv", "https://example.invalid/server-only.csv")) {
    changed <- uploaded
    changed$datapath <- path
    expect_error(first_path(changed, "fileUpload"), rejection)
  }
  latest <- upload_fixture(first, "fileUpload", csv)
  expect_error(first_path(uploaded, "fileUpload"), rejection)
  workspace <- upload_fixture(first, "workspaceUpload", json)
  stopifnot(identical(first_path(workspace, "workspaceUpload"), workspace$datapath[[1]]),
    identical(first_path(latest, "fileUpload"), latest$datapath[[1]]))
  expect_error(first_path(workspace, "fileUpload"), rejection)
  unlink(latest$datapath)
  expect_error(first_path(latest, "fileUpload"), "The uploaded file is unavailable.")
})

# Count parser calls to prove rejected inputs never reach either file reader.
reads <- c(csv = 0L, workspace = 0L)
read_csv <- app_env$read_upload_table
read_workspace <- app_env$read_workspace
app_env$read_upload_table <- function(...) {
  reads[["csv"]] <<- reads[["csv"]] + 1L
  read_csv(...)
}
app_env$read_workspace <- function(...) {
  reads[["workspace"]] <<- reads[["workspace"]] + 1L
  read_workspace(...)
}
shiny::testServer(app_env$server, session = upload_test_session(), {
  session$setInputs(dataset = "New Zealand", csvFormat = "samples",
    confirmImportBtn = 0, restoreWorkspace = 0, undoDataBtn = 0)
  original <- transform(samples, soil = "Existing")
  change_samples(original, "Initial")
  previous <- undo_state()
  session$setInputs(fileUpload = list(datapath = csv), workspaceUpload = list(datapath = json))
  stopifnot(identical(output$uploadError, rejection), identical(output$workspaceError, rejection),
    all(reads == 0L), is.null(pending_upload()), is.null(pending_workspace()))

  upload_fixture(session, "fileUpload", csv)
  upload_fixture(session, "workspaceUpload", json)
  stopifnot(all(reads == 1L), !is.null(pending_upload()), !is.null(pending_workspace()),
    output$uploadError == "", output$workspaceError == "")
  # A forged value must also discard an earlier, valid preview.
  session$setInputs(fileUpload = list(datapath = csv), workspaceUpload = list(datapath = json))
  session$setInputs(confirmImportBtn = 1, restoreWorkspace = 1)
  stopifnot(all(reads == 1L), is.null(pending_upload()), is.null(pending_workspace()),
    identical(output$uploadError, rejection), identical(output$workspaceError, rejection),
    identical(soil_data(), original), identical(undo_state(), previous))

  upload_fixture(session, "fileUpload", csv)
  session$setInputs(confirmImportBtn = 2)
  stopifnot(identical(soil_data()$soil, c("Existing", "Uploaded")), output$uploadError == "")
  session$setInputs(undoDataBtn = 1)
  stopifnot(identical(soil_data(), original))
  upload_fixture(session, "workspaceUpload", json)
  session$setInputs(restoreWorkspace = 2)
  stopifnot(identical(soil_data(), samples), output$workspaceError == "", all(reads == 2L))
})
unlink(c(csv, json))
cat("Upload security: session registration, forged paths, preview invalidation and recovery PASS\n")
