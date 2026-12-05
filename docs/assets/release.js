"use strict";

const appcast = "https://raw.githubusercontent.com/kudala-bharani/notepad-for-mac/main/updates/appcast.xml";
const sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle";
const repository = "https://github.com/kudala-bharani/notepad-for-mac";

async function refreshDownload() {
  const response = await fetch(appcast, { credentials: "omit", referrerPolicy: "no-referrer" });
  if (!response.ok) return;

  const feed = new DOMParser().parseFromString(await response.text(), "application/xml");
  const release = feed.querySelector("channel > item");
  const version = release?.getElementsByTagNameNS(sparkle, "shortVersionString")[0]?.textContent.trim();
  const minimum = release?.getElementsByTagNameNS(sparkle, "minimumSystemVersion")[0]?.textContent.trim();
  const download = release?.querySelector(":scope > enclosure")?.getAttribute("url");
  if (!version || !download || !/^\d+(\.\d+)+$/.test(version)) return;

  const url = new URL(download);
  const path = url.pathname.match(/^\/kudala-bharani\/notepad-for-mac\/releases\/download\/(v[\d.]+(?:-preview)?)\/Notepad-([\d.]+)\.dmg$/);
  if (url.origin !== "https://github.com" || !path || path[2] !== version) return;
  const tag = path[1];
  if (tag !== `v${version}` && tag !== `v${version}-preview`) return;

  document.querySelectorAll("[data-download]").forEach(link => { link.href = url.href; });
  document.querySelector("[data-release]").href = `${repository}/releases/tag/${tag}`;
  document.querySelector("[data-version]").textContent = tag.endsWith("-preview") ? `${version} Preview` : version;
  if (minimum && /^\d+(\.\d+)*$/.test(minimum)) {
    document.querySelector("[data-platform]").textContent = `macOS ${minimum.replace(/\.0$/, "")} or later`;
  }
}

// The HTML includes a verified direct download when the feed is unavailable.
refreshDownload().catch(() => {});
