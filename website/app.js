const REPOS = [
  document.body.dataset.repo || "Arct-Developments/Oxyn",
  "vedanimefan/Oxyn",
];

const API = "https://api.github.com";
const CACHE_KEY = "oxyn-release-cache-v1";
const CACHE_TTL = 10 * 60 * 1000;

const $ = (id) => document.getElementById(id);

function formatCount(value) {
  return new Intl.NumberFormat("en", { notation: "compact" }).format(value);
}

function formatSize(bytes) {
  if (!bytes) return "";
  const mb = bytes / (1024 * 1024);
  return `${mb < 10 ? mb.toFixed(1) : Math.round(mb)} MB`;
}

function formatDate(value) {
  try {
    return new Intl.DateTimeFormat("en", {
      year: "numeric",
      month: "short",
      day: "numeric",
    }).format(new Date(value));
  } catch {
    return "";
  }
}

function classify(asset) {
  const name = asset.name.toLowerCase();
  if (name.endsWith(".apk")) return "android";
  if (name.endsWith(".aab")) return "aab";
  if (name.endsWith(".flatpak")) return "linux";
  if (name.endsWith(".zip") && name.includes("windows")) return "windows";
  if (name.endsWith(".zip") && name.includes("macos")) return "macos";
  if (name.endsWith(".zip") && name.includes("linux")) return "linux";
  if (name.endsWith(".exe") || name.endsWith(".msi")) return "windows";
  if (name.endsWith(".dmg")) return "macos";
  if (name.includes("sha256")) return "checksums";
  return "other";
}

function readCache() {
  try {
    const raw = sessionStorage.getItem(CACHE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    if (!parsed.at || Date.now() - parsed.at > CACHE_TTL) return null;
    return parsed;
  } catch {
    return null;
  }
}

function writeCache(payload) {
  try {
    sessionStorage.setItem(
      CACHE_KEY,
      JSON.stringify({ at: Date.now(), ...payload }),
    );
  } catch {
    // Private mode or storage disabled; fetching again is fine.
  }
}

async function loadReleases() {
  const cached = readCache();
  if (cached) return cached;

  let lastError;
  for (const repo of REPOS) {
    try {
      const response = await fetch(
        `${API}/repos/${repo}/releases?per_page=30`,
        {
          headers: { Accept: "application/vnd.github+json" },
        },
      );
      if (response.status === 404) {
        lastError = new Error(`Repository ${repo} was not found.`);
        continue;
      }
      if (response.status === 403) {
        throw new Error(
          "GitHub rate limit reached. Open the releases page to download.",
        );
      }
      if (!response.ok) {
        throw new Error(`GitHub returned ${response.status}.`);
      }
      const releases = await response.json();
      if (!Array.isArray(releases)) throw new Error("Unexpected release data.");
      const payload = { repo, releases };
      writeCache(payload);
      return payload;
    } catch (error) {
      lastError = error;
    }
  }
  throw lastError || new Error("Could not load releases.");
}

function chooseLatest(releases) {
  const published = releases.filter((release) => !release.draft);
  return (
    published.find((release) => !release.prerelease) ||
    published[0] ||
    null
  );
}

function totalDownloads(releases, latest) {
  const seen = new Set();
  let total = 0;
  for (const release of releases) {
    if (!release || release.draft || seen.has(release.id)) continue;
    seen.add(release.id);
    for (const asset of release.assets || []) {
      if (asset.name.toLowerCase().includes("sha256")) continue;
      total += Number(asset.download_count) || 0;
    }
  }
  // The API can lag behind a just-finished download; keep the headline honest.
  return total;
}

function recommendedForPlatform(assets) {
  const byKind = groupAssets(assets);
  const ua = navigator.userAgent;
  let platform = "android";
  if (/Android/i.test(ua)) platform = "android";
  else if (/Win/i.test(ua)) platform = "windows";
  else if (/Mac/i.test(ua)) platform = "macos";
  else if (/Linux/i.test(ua)) platform = "linux";

  if (platform === "android") {
    return (
      byKind.android.find((asset) => asset.name.includes("universal")) ||
      byKind.android.find((asset) => asset.name.includes("arm64")) ||
      byKind.android[0]
    );
  }
  if (platform === "windows") return byKind.windows[0];
  if (platform === "macos") return byKind.macos[0];
  if (platform === "linux") return byKind.linux[0];
  return null;
}

function groupAssets(assets) {
  const groups = {
    android: [],
    windows: [],
    macos: [],
    linux: [],
    checksums: [],
    other: [],
    aab: [],
  };
  for (const asset of assets) {
    groups[classify(asset)].push(asset);
  }
  groups.android.sort((a, b) => {
    const score = (asset) =>
      asset.name.includes("universal")
        ? 0
        : asset.name.includes("arm64")
          ? 1
          : asset.name.includes("armeabi")
            ? 2
            : 3;
    return score(a) - score(b);
  });
  return groups;
}

function button(label, href, primary = false) {
  const link = document.createElement("a");
  link.className = `button ${primary ? "primary" : "ghost"}`;
  link.href = href;
  link.rel = "noopener";
  link.textContent = label;
  return link;
}

function card({ title, description, asset, assets, primary, count }) {
  const article = document.createElement("article");
  article.className = `download-card${primary ? " primary" : ""}`;

  const heading = document.createElement("h3");
  heading.textContent = title;
  article.append(heading);

  const copy = document.createElement("p");
  copy.textContent = description;
  article.append(copy);

  const spacer = document.createElement("div");
  spacer.className = "spacer";
  article.append(spacer);

  if (asset) {
    article.append(
      button(
        `Download ${asset.name.split(".").pop().toUpperCase()}`,
        asset.browser_download_url,
        primary,
      ),
    );
    const meta = document.createElement("small");
    const pieces = [];
    if (asset.size) pieces.push(formatSize(asset.size));
    if (typeof asset.download_count === "number") {
      pieces.push(`${asset.download_count.toLocaleString()} downloads`);
    }
    meta.textContent = pieces.join(" · ");
    article.append(meta);

    if (assets && assets.length > 1) {
      const list = document.createElement("div");
      list.className = "asset-list";
      for (const other of assets) {
        if (other === asset) continue;
        const link = document.createElement("a");
        link.href = other.browser_download_url;
        link.rel = "noopener";
        const label =
          other.name
            .replace(/^oxyn-[^-]+-/, "")
            .replace(/\.(apk|zip|flatpak)$/i, "") || other.name;
        link.textContent = label;
        list.append(link);
      }
      if (list.childElementCount) article.append(list);
    }
  } else {
    const note = document.createElement("small");
    note.textContent = "Not included in this release yet.";
    article.append(note);
  }

  if (typeof count === "number") {
    article.title = `${count.toLocaleString()} downloads`;
  }
  return article;
}

function render(payload) {
  const { releases, repo } = payload;
  const latest = chooseLatest(releases);
  const releasesUrl = `https://github.com/${repo}/releases`;
  $("repo-link").href = `https://github.com/${repo}`;
  $("footer-github").href = `https://github.com/${repo}`;
  $("footer-releases").href = releasesUrl;
  $("all-releases").href = releasesUrl;

  if (!latest) {
    throw new Error("No published release yet. Build one with a v1 tag.");
  }

  const assets = latest.assets || [];
  const groups = groupAssets(assets);
  const recommended = recommendedForPlatform(assets);
  const downloads = totalDownloads(releases, latest);

  $("download-count").textContent = formatCount(downloads);
  $("download-count").title = `${downloads.toLocaleString()} downloads`;
  $("latest-version").textContent = latest.tag_name;

  if (recommended) {
    const primary = $("primary-download");
    primary.href = recommended.browser_download_url;
    primary.textContent = `Download for ${platformName()}`;
    primary.rel = "noopener";
  }

  const grid = $("download-grid");
  grid.replaceChildren();

  const isAndroid = /Android/i.test(navigator.userAgent);
  const isWindows = /Win/i.test(navigator.userAgent);
  const isMac = /Mac/i.test(navigator.userAgent);
  const isLinux = /Linux/i.test(navigator.userAgent);

  grid.append(
    card({
      title: "Android",
      description:
        "Universal APK works everywhere. Use the smaller arm64 build for most phones.",
      asset:
        groups.android.find((asset) => asset.name.includes("universal")) ||
        groups.android[0],
      assets: groups.android,
      primary: isAndroid || (!isWindows && !isMac && !isLinux),
      count: groups.android.reduce(
        (sum, asset) => sum + (asset.download_count || 0),
        0,
      ),
    }),
    card({
      title: "Windows",
      description: "Portable x64 build. Unzip and run oxyn.exe.",
      asset: groups.windows[0],
      assets: groups.windows,
      primary: isWindows,
      count: groups.windows.reduce(
        (sum, asset) => sum + (asset.download_count || 0),
        0,
      ),
    }),
    card({
      title: "macOS",
      description: "Native macOS app bundle. Unzip and drag Oxyn to Applications.",
      asset: groups.macos[0],
      assets: groups.macos,
      primary: isMac,
      count: groups.macos.reduce(
        (sum, asset) => sum + (asset.download_count || 0),
        0,
      ),
    }),
    card({
      title: "Linux",
      description: "Flatpak bundle for x86_64. Install with your software centre.",
      asset: groups.linux[0],
      assets: groups.linux,
      primary: isLinux,
      count: groups.linux.reduce(
        (sum, asset) => sum + (asset.download_count || 0),
        0,
      ),
    }),
    card({
      title: "Source",
      description:
        "GPL-3.0. Read the code, build from source or open an issue on GitHub.",
      asset: null,
      primary: false,
    }),
  );

  const sourceCard = grid.lastElementChild;
  const sourceLink = button("View on GitHub", `https://github.com/${repo}`);
  sourceCard.querySelector(".spacer").after(sourceLink);

  const status = $("release-status");
  const assetCount = assets.filter(
    (asset) => !asset.name.toLowerCase().includes("sha256"),
  ).length;
  status.textContent = `${latest.name || latest.tag_name} · ${assetCount} files · ${formatDate(latest.published_at)}`;
  status.classList.remove("error");

  const checksum = groups.checksums[0];
  if (checksum) {
    const link = $("checksums");
    link.href = checksum.browser_download_url;
    link.hidden = false;
    link.textContent = "SHA256 checksums";
  } else {
    $("checksums").hidden = true;
  }

  $("release-meta").textContent = `${downloads.toLocaleString()} total downloads across ${releases.filter((release) => !release.draft).length} releases`;

  // Show every release asset, including builds that do not get a platform card.
  const extra = $("release-assets");
  extra.replaceChildren();
  const extras = [...groups.aab, ...groups.other].filter(
    (asset) => !asset.name.toLowerCase().includes("sha256"),
  );
  if (extras.length) {
    const title = document.createElement("p");
    title.className = "muted";
    title.textContent = "Other files";
    const list = document.createElement("div");
    list.className = "asset-list";
    for (const asset of extras) {
      const link = document.createElement("a");
      link.href = asset.browser_download_url;
      link.rel = "noopener";
      link.textContent = `${asset.name} · ${formatSize(asset.size)}`;
      list.append(link);
    }
    extra.append(title, list);
  }
}

function platformName() {
  const ua = navigator.userAgent;
  if (/Android/i.test(ua)) return "Android";
  if (/Win/i.test(ua)) return "Windows";
  if (/Mac/i.test(ua)) return "macOS";
  if (/Linux/i.test(ua)) return "Linux";
  return "Android";
}

function renderError(error) {
  const status = $("release-status");
  status.textContent =
    "Could not load the latest release automatically. Use GitHub releases to download.";
  status.classList.add("error");
  const grid = $("download-grid");
  grid.replaceChildren();
  const fallback = document.createElement("article");
  fallback.className = "download-card primary";
  fallback.innerHTML = "";
  const title = document.createElement("h3");
  title.textContent = "GitHub releases";
  const copy = document.createElement("p");
  copy.textContent =
    error && error.message
      ? error.message
      : "Open the releases page for the newest build.";
  const link = button(
    "Open releases",
    "https://github.com/Arct-Developments/Oxyn/releases",
    true,
  );
  fallback.append(title, copy, link);
  grid.append(fallback);
}

loadReleases()
  .then(render)
  .catch(renderError);
