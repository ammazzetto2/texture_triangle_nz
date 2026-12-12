# MockShinySession has no upload transport. Use Shiny's real upload context and
# mirror its uploadEnd setter so server tests exercise registered temporary files.
upload_test_session <- function() {
  session <- shiny::MockShinySession$new()
  context <- shiny:::FileUploadContext$new()
  session$userData$upload_context <- context
  session$`@uploadInit` <- function(fileInfos) {
    list(jobId = context$createUploadOperation(fileInfos))
  }
  session$`@uploadEnd` <- function(jobId, inputId) {
    file <- context$getUploadOperation(jobId)$finish()
    .subset2(session$input, "impl")$set(inputId, file)
    invisible()
  }
  # Real Shiny sessions lock their method bindings.
  lockBinding("@uploadEnd", session)
  session$onSessionEnded(function() context$rmUploadDirs())
  session
}

upload_fixture <- function(session, input_id, path, name = basename(path)) {
  size <- file.info(path)$size
  job <- session$`@uploadInit`(list(list(name = name, size = size, type = "application/octet-stream")))
  operation <- session$userData$upload_context$getUploadOperation(job$jobId)
  operation$fileBegin()
  operation$fileChunk(readBin(path, "raw", n = size))
  operation$fileEnd()
  session$`@uploadEnd`(job$jobId, input_id)
  session$flushReact()
  invisible(shiny::isolate(session$input[[input_id]]))
}
