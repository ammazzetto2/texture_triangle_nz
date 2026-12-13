// Name each dialog before Bootstrap displays it and moves focus inside.
document.addEventListener("show.bs.modal", event => {
  const modal = event.target;
  modal.addEventListener("keydown", event => {
    if (event.key !== "Tab") return;
    // Wrap at the boundaries before focus can leave the document for browser chrome.
    // Read the controls each time because workspace uploads add a Restore button.
    const controls = Array.from(modal.querySelectorAll("a[href], button, input, select, textarea, [tabindex]"))
      .filter(element => element.tabIndex >= 0 && !element.matches(":disabled") &&
        element.getClientRects().length > 0 && getComputedStyle(element).visibility === "visible");
    const index = controls.indexOf(document.activeElement);
    if (event.shiftKey ? index <= 0 : index === controls.length - 1) {
      event.preventDefault();
      const target = event.shiftKey ? controls[controls.length - 1] : controls[0];
      (target || modal).focus();
    }
  });

  const title = modal.querySelector("[data-modal-return]");
  if (!title) return;

  modal.setAttribute("aria-labelledby", title.id);
  const heading = title.closest(".modal-title");
  heading.tabIndex = -1;
  modal.addEventListener("shown.bs.modal", () => {
    const target = modal.querySelector(title.dataset.modalFocus || ".modal-title");
    (target || heading).focus();
  }, { once: true });
  modal.addEventListener("hidden.bs.modal", () => {
    // A replacement dialog owns focus, including the enlarged chart after choosing.
    const current = document.getElementById("shiny-modal");
    if (current && current !== modal) return;
    document.querySelector(title.dataset.modalReturn)?.focus();
  }, { once: true });
});
