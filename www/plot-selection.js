document.addEventListener("click", event => {
  const image = event.target.closest(".sample-click-plot img[data-sample-points]");
  if (!image || !image.complete || !image.naturalWidth) return;
  const map = JSON.parse(image.getAttribute("data-sample-points"));
  const bounds = image.getBoundingClientRect();
  const x = event.clientX - bounds.left;
  const y = event.clientY - bounds.top;
  // Measure proximity in displayed CSS pixels for both pointer and touch input.
  const nearby = map.points.map(point => ({
    row: point.row,
    distance: Math.hypot(point.x * bounds.width - x, point.y * bounds.height - y),
  })).filter(point => point.distance <= 12).sort((a, b) => a.distance - b.distance);
  if (!nearby.length) return;
  Shiny.setInputValue("plotSampleClick", {
    rows: nearby.map(point => point.row), revision: map.revision,
    system: map.system, view: image.parentElement.id,
  }, { priority: "event" });
});

// Cancel, Escape, and backdrop dismissal all close the chooser through this event.
document.addEventListener("shown.bs.modal", event => {
  const modal = event.target;
  const title = modal.querySelector("#plot-selection-title");
  if (!title) return;
  modal.addEventListener("hidden.bs.modal", () => {
    Shiny.setInputValue("cancelPlotSelection", title.dataset.selectionId, { priority: "event" });
  }, { once: true });
});
