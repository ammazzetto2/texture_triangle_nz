// Register the browser's leave-page warning only while the workspace is dirty.
function warnBeforeLeavingWorkspace(event) {
  event.preventDefault();
  event.returnValue = "";
}

Shiny.addCustomMessageHandler("workspace-dirty", dirty => {
  window.removeEventListener("beforeunload", warnBeforeLeavingWorkspace);
  if (dirty) window.addEventListener("beforeunload", warnBeforeLeavingWorkspace);
});
