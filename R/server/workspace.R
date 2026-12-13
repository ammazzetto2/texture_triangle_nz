# Workspace downloads and staged restoration within the current session.
pending_workspace <- reactiveVal(NULL)
workspace_error <- reactiveVal("")
saved_workspace <- reactiveVal(list(samples = isolate(soil_data()),
  settings = workspace_settings("New Zealand", TRUE, TRUE)))

current_workspace_settings <- function() {
  workspace_settings(input$dataset, !identical(input$showSampleLabels, FALSE),
    !identical(input$avoidLabelOverlap, FALSE), selected_sample())
}

current_workspace <- reactive({
  req(input$dataset)
  samples <- soil_data()
  rownames(samples) <- NULL
  list(samples = samples, settings = current_workspace_settings())
})
workspace_dirty <- reactive({
  !isTRUE(all.equal(current_workspace(), saved_workspace(), tolerance = 0))
})
output$workspaceSaveStatus <- renderUI({
  dirty <- workspace_dirty()
  tags$span(class = if (dirty) "workspace-unsaved" else NULL,
    if (dirty) "Unsaved changes — save workspace before leaving." else "No unsaved changes")
})
observe({
  session$sendCustomMessage("workspace-dirty", workspace_dirty())
})

apply_workspace_settings <- function(settings) {
  freezeReactiveValue(input, "dataset")
  updateSelectInput(session, "dataset", selected = settings$classification_system)
  updateCheckboxInput(session, "showSampleLabels", value = settings$chart$show_labels)
  updateCheckboxInput(session, "avoidLabelOverlap", value = settings$chart$avoid_overlap)
  selected_sample(settings$chart$selected_row)
}

observeEvent(input$workspaceBtn, {
  pending_workspace(NULL)
  workspace_error("")
  showModal(modalDialog(title = tags$span(id = "workspace-title",
    `data-modal-return` = "#workspaceBtn", "Save or restore workspace"),
    tags$p("Save samples, the classification system, label settings and highlighted sample."),
    downloadButton("downloadWorkspace", "Save workspace", class = "btn-primary"),
    fileInput("workspaceUpload", "Choose a workspace JSON file", accept = ".json", width = "100%"),
    tags$p(class = "entry-error", role = "alert", textOutput("workspaceError", inline = TRUE)),
    uiOutput("workspacePreview"),
    easyClose = TRUE, footer = modalButton("Close")))
})
output$workspaceError <- renderText(workspace_error())
output$downloadWorkspace <- downloadHandler(
  filename = function() "soil_texture_workspace.json",
  contentType = "application/json",
  content = function(file) {
    snapshot <- current_workspace()
    write_workspace(file, snapshot$samples, snapshot$settings)
    # Update the baseline only after the requested JSON file is written.
    saved_workspace(snapshot)
  }
)
observeEvent(input$workspaceUpload, {
  req(input$workspaceUpload)
  pending_workspace(NULL)
  workspace_error("")
  tryCatch({
    path <- uploaded_file_path(input$workspaceUpload, "workspaceUpload")
    pending_workspace(read_workspace(path))
  }, error = function(e) workspace_error(conditionMessage(e)))
})
output$workspacePreview <- renderUI({
  saved <- pending_workspace()
  if (is.null(saved)) return(NULL)
  tagList(
    tags$p(paste(nrow(saved$samples), "sample(s) using",
      classification_definition(saved$settings$classification_system)$display)),
    if (is.null(saved$application)) {
      tags$p("This older workspace has no application version information.")
    } else {
      tagList(
        tags$p(paste("Saved with Soil Texture Triangle", saved$application$version,
          "using R", saved$application$r_version)),
        if (!identical(saved$application$version, application_version)) {
          tags$p(class = "system-warning", paste("This file was saved with a different app version.",
            "Results will be recalculated using Soil Texture Triangle", application_version))
        })
    },
    tags$p("Restore replaces the current samples and chart settings. Undo restores the previous samples, system and chart settings."),
    actionButton("restoreWorkspace", "Restore workspace", class = "btn-primary"))
})
observeEvent(input$restoreWorkspace, {
  saved <- pending_workspace()
  req(saved)
  previous_settings <- current_workspace_settings()
  change_samples(saved$samples, "Restored workspace")
  previous <- undo_state()
  previous$workspace <- previous_settings
  previous$saved_workspace <- saved_workspace()
  undo_state(previous)
  apply_workspace_settings(saved$settings)
  saved_workspace(saved[c("samples", "settings")])
  pending_upload(NULL)
  upload_error("")
  manual_error("")
  edit_target(NULL)
  edit_error("")
  review_only(FALSE)
  results_page(1L)
  updateCheckboxInput(session, "reviewOnly", value = FALSE)
  updateTextInput(session, "sampleSearch", value = "")
  updateTabsetPanel(session, "workspaceView", selected = "triangle")
  pending_workspace(NULL)
  removeModal()
}, ignoreInit = TRUE)
