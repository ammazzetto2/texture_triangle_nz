# Sample highlighting, shared positions, chart dialogs, rendering, and PNG exports.
# Loaded into the current server session by soil_triangle.R.

pending_plot_selection <- reactiveVal(NULL)
plot_selection_id <- reactiveVal(0L)
observeEvent(input$viewSample, {
  row <- current_row(input$viewSample)
  req(row)
  pending_plot_selection(NULL)
  selected_sample(row)
  updateTabsetPanel(session, "workspaceView", selected = "triangle")
})
observeEvent(input$clearPlotSelection, selected_sample(NULL), ignoreInit = TRUE)
selection_summary <- reactive({
  row <- selected_sample()
  if (is.null(row)) return(tags$p("Click a sample point or use View in Results to highlight it."))
  sample <- classified_data()[row, ]
  tags$p(role = "status", tags$strong(sample$soil),
    paste0(": sand ", sample$sand, "%, silt ", sample$silt, "%, clay ", sample$clay, "%. "),
    if (is.na(sample$classification)) paste("Candidates:", sample$classification_candidates) else sample$classification)
})
output$plotSelection <- renderUI(tagList(selection_summary(),
  if (!is.null(selected_sample())) actionButton("clearPlotSelection", "Clear highlight", class = "btn-outline-primary")))
output$enlargedSelection <- renderUI(selection_summary())

observeEvent(input$plotSampleClick, {
  target <- input$plotSampleClick
  req(is.list(target), identical(target$system, input$dataset),
    is.character(target$view), length(target$view) == 1L,
    target$view %in% c("ternaryPlot", "enlargedPlot"))
  rows <- unique(unlist(target$rows, use.names = FALSE))
  req(is.numeric(rows), length(rows) > 0L, length(rows) <= nrow(soil_data()))
  rows <- vapply(rows, function(row) {
    valid <- current_row(list(row = row, revision = target$revision))
    if (is.null(valid)) NA_integer_ else valid
  }, integer(1))
  req(!anyNA(rows))
  pending_plot_selection(NULL)
  if (length(rows) == 1L) {
    selected_sample(rows[1])
    return()
  }
  plot_selection_id(plot_selection_id() + 1L)
  choice_id <- as.character(plot_selection_id())
  pending_plot_selection(list(id = choice_id, rows = rows, revision = target$revision,
    system = target$system, view = target$view))
  samples <- soil_data()[rows, ]
  choices <- sprintf("%d. %s — sand %g%%, silt %g%%, clay %g%%", rows, samples$soil,
    samples$sand, samples$silt, samples$clay)
  showModal(modalDialog(title = tags$span(id = "plot-selection-title", `data-selection-id` = choice_id,
    `data-modal-focus` = "#clickedSampleRow",
    `data-modal-return` = if (target$view == "enlargedPlot") "#enlargePlotBtn" else "#classification-workspace",
    "Choose a sample"),
    tags$p("These samples are close to the position you clicked. Row numbers distinguish repeated names."),
    selectInput("clickedSampleRow", "Sample", choices = stats::setNames(rows, choices),
      width = "100%", selectize = FALSE),
    footer = tagList(modalButton("Cancel"), actionButton("confirmPlotSelection", "Highlight sample", class = "btn-primary")),
    easyClose = TRUE))
})
observeEvent(input$cancelPlotSelection, {
  pending <- pending_plot_selection()
  # A delayed dismissal from an older dialog cannot cancel a newer choice.
  req(pending, identical(input$cancelPlotSelection, pending$id))
  pending_plot_selection(NULL)
  if (pending$view == "enlargedPlot") show_enlarged_plot()
}, ignoreInit = TRUE)
observeEvent(input$confirmPlotSelection, {
  pending <- pending_plot_selection()
  req(pending)
  row <- current_row(list(row = suppressWarnings(as.numeric(input$clickedSampleRow)), revision = pending$revision))
  if (is.null(row) || !identical(pending$system, input$dataset)) {
    pending_plot_selection(NULL)
    removeModal()
    showNotification("The workspace changed. Click a sample point again.", type = "message")
    return()
  }
  req(row %in% pending$rows)
  selected_sample(row)
  pending_plot_selection(NULL)
  removeModal()
  if (pending$view == "enlargedPlot") show_enlarged_plot()
}, ignoreInit = TRUE)
coincident_groups <- reactive(coincident_sample_groups(soil_data()))
output$coincidentControl <- renderUI({
  groups <- coincident_groups()
  if (!nrow(groups)) return(NULL)
  actionButton("coincidentBtn", paste("Shared positions", nrow(groups)), class = "btn-outline-primary")
})
observeEvent(input$coincidentBtn, {
  req(nrow(coincident_groups()))
  showModal(modalDialog(title = tags$span(id = "shared-positions-title",
    `data-modal-return` = "#coincidentBtn", "Samples at shared positions"),
    tags$p("Count labels show samples with identical sand, silt and clay percentages."),
    uiOutput("coincidentChoices"),
    tags$div(class = "coincident-table", tabindex = "0", role = "region",
      `aria-label` = "Samples at the selected position", uiOutput("coincidentSamples")),
    easyClose = TRUE, footer = modalButton("Close")))
})
output$coincidentChoices <- renderUI({
  groups <- coincident_groups()
  if (!nrow(groups)) return(tags$p("There are no shared positions."))
  labels <- sprintf("Sand %s%%, silt %s%%, clay %s%% (%d samples)",
    groups$sand, groups$silt, groups$clay, groups$count)
  selectInput("coincidentGroup", "Position", width = "100%", choices = stats::setNames(seq_len(nrow(groups)), labels),
    selectize = FALSE)
})
output$coincidentSamples <- renderUI({
  groups <- coincident_groups()
  index <- suppressWarnings(as.integer(input$coincidentGroup))
  req(length(index) == 1L, !is.na(index), index >= 1L, index <= nrow(groups))
  rows <- groups$rows[[index]]
  build_plain_table(data.frame(Row = rows, Sample = soil_data()$soil[rows]))
})

observeEvent(input$classKeyBtn, {
  definition <- classification_definition(input$dataset)
  labels <- unique(definition$data$Label)
  key <- lapply(labels, function(label) {
    short <- definition$label_overrides[[canonical_texture_label(label)]]$text
    tags$tr(tags$td(if (is.null(short)) label else short), tags$td(canonical_texture_label(label)))
  })
  showModal(modalDialog(title = tags$span(id = "class-key-title",
    `data-modal-return` = "#classKeyBtn", "Class key"), tags$p(definition$display),
    tags$table(class = "table", tags$thead(tags$tr(tags$th(scope = "col", "Plot label"), tags$th(scope = "col", "Class"))),
               tags$tbody(key)), easyClose = TRUE, footer = modalButton("Close")))
})
show_enlarged_plot <- function() {
  showModal(modalDialog(title = tags$span(id = "enlarged-plot-title",
    `data-modal-return` = "#enlargePlotBtn", "Enlarged triangle"), size = "l",
    tags$div(class = "plot-selection enlarged-selection", uiOutput("enlargedSelection")),
    tags$div(class = "enlarged-plot sample-click-plot", imageOutput("enlargedPlot", height = "100%")),
    tags$p(class = "field-help", "Click a sample point to highlight it. Close to change chart controls."),
    easyClose = TRUE, footer = modalButton("Close")))
}
observeEvent(input$enlargePlotBtn, show_enlarged_plot())

current_plot <- function(text_scale = 1) {
  build_soil_plot(soil_data(), input$dataset, text_scale = text_scale,
    show_labels = !identical(input$showSampleLabels, FALSE), selected_row = selected_sample(),
    avoid_overlap = !identical(input$avoidLabelOverlap, FALSE))
}
output$downloadPlotBtn <- downloadHandler(
  filename = function() paste0("soil_texture_", gsub("[^a-z0-9]+", "_", tolower(input$dataset)), ".png"),
  contentType = "image/png",
  content = function(file) {
    plot <- current_plot() + ggplot2::labs(title = classification_definition(input$dataset)$display,
      caption = "Label lines lead to sample points. Long names may be shortened; full names are in the CSV export.")
    ggplot2::ggsave(file, plot = plot, device = "png", width = 10, height = 9, units = "in", dpi = 300, bg = "white")
  }
)
plot_description <- reactive({
  req(input$dataset)
  paste("Soil texture triangle for", classification_definition(input$dataset)$display,
    "with", nrow(soil_data()), "sample points. Axes show sand, silt and clay percentages.",
    "Click a sample point to highlight it. Choose a sample when several points are close together.",
    "Open the Results tab for sample names, exact percentages, classifications and review status.",
    "The Class key lists region names. Count labels mark identical compositions. Use Shared positions to inspect their sample names.",
    "Label lines lead to sample points. Arrange sample labels reduces overlap and hides ordinary labels when space is limited. Long chart labels may be shortened; full names are in Results.")
})
interactive_plot_image <- function(view) {
  req(input$dataset)
  width <- session$clientData[[paste0("output_", view, "_width")]]
  height <- session$clientData[[paste0("output_", view, "_height")]]
  dimensions <- c(width, height)
  req(length(dimensions) == 2L, all(is.finite(dimensions)), all(dimensions > 0))
  ratio <- session$clientData$pixelratio
  if (is.null(ratio) || !is.finite(ratio) || ratio <= 0) ratio <- 1
  text_scale <- if (view == "ternaryPlot") max(0.65, min(1, width / 750, height / 560)) else 1
  plot <- current_plot(text_scale)
  map <- list(revision = data_revision(), system = input$dataset)
  path <- shiny::plotPNG(function() {
    map$points <<- draw_soil_plot(plot)
  }, width = width * ratio, height = height * ratio, res = 72 * ratio)
  list(src = path, contentType = "image/png", width = width, height = height,
    alt = plot_description(), `data-sample-points` = as.character(jsonlite::toJSON(map, auto_unbox = TRUE, dataframe = "rows")))
}
output$enlargedPlot <- renderImage(interactive_plot_image("enlargedPlot"), deleteFile = TRUE)
output$ternaryPlot <- renderImage(interactive_plot_image("ternaryPlot"), deleteFile = TRUE)
