const revealTargets = document.querySelectorAll("[data-reveal]");

if ("IntersectionObserver" in window) {
  const observer = new IntersectionObserver(
    (entries) => {
      for (const entry of entries) {
        if (entry.isIntersecting) {
          entry.target.classList.add("is-visible");
          observer.unobserve(entry.target);
        }
      }
    },
    { threshold: 0.15 }
  );

  for (const target of revealTargets) {
    observer.observe(target);
  }
} else {
  for (const target of revealTargets) {
    target.classList.add("is-visible");
  }
}

// Release filenames include the version. Keep the verified link in the HTML
// usable while the lookup runs or if GitHub's public API is unavailable.
async function updateApkDownloads() {
  try {
    const response = await fetch("https://api.github.com/repos/shikdershondhi/rent/releases/latest");
    if (!response.ok) return;

    const release = await response.json();
    const apks = release.assets.filter(asset => asset.state === "uploaded" && /\.apk$/i.test(asset.name));
    const apk = apks.find(asset => /universal/i.test(asset.name)) ?? apks[0];
    if (apk) {
      for (const link of document.querySelectorAll("[data-apk-download]")) {
        link.href = apk.browser_download_url;
      }
    }
  } catch {
    // Keep the direct download embedded in the page.
  }
}

updateApkDownloads();
