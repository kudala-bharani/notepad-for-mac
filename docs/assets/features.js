"use strict";

const controls = document.querySelector(".feature-controls");
const tabs = Array.from(controls.querySelectorAll("a"));
const panels = tabs.map(tab => document.querySelector(tab.hash));
const compact = window.matchMedia("(max-width: 690px)");

function showPanel(index, focus = false) {
  tabs.forEach((tab, position) => {
    const selected = position === index;
    tab.setAttribute("aria-selected", String(selected));
    tab.tabIndex = selected ? 0 : -1;
    panels[position].hidden = !selected;
  });

  if (focus) tabs[index].focus();
}

function syncWithLocation() {
  const index = tabs.findIndex(tab => tab.hash === window.location.hash);
  if (index !== -1) showPanel(index);
}

function updateOrientation() {
  controls.setAttribute("aria-orientation", compact.matches ? "horizontal" : "vertical");
}

controls.setAttribute("role", "tablist");
updateOrientation();
compact.addEventListener("change", updateOrientation);
tabs.forEach((tab, index) => {
  const panel = panels[index];
  tab.setAttribute("role", "tab");
  tab.setAttribute("aria-controls", panel.id);
  panel.setAttribute("role", "tabpanel");
  panel.setAttribute("aria-labelledby", tab.id);
  panel.tabIndex = 0;

  tab.addEventListener("click", event => {
    event.preventDefault();
    showPanel(index);
  });

  tab.addEventListener("keydown", event => {
    let next;
    switch (event.key) {
      case "ArrowDown":
      case "ArrowRight":
        next = (index + 1) % tabs.length;
        break;
      case "ArrowUp":
      case "ArrowLeft":
        next = (index + tabs.length - 1) % tabs.length;
        break;
      case "Home":
        next = 0;
        break;
      case "End":
        next = tabs.length - 1;
        break;
      case " ":
        next = index;
        break;
      default:
        return;
    }
    event.preventDefault();
    showPanel(next, true);
  });
});

showPanel(0);
syncWithLocation();
window.addEventListener("hashchange", syncWithLocation);
