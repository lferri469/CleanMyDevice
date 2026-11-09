/* CleanMyDevice — UI web locale (WKWebView) */
(() => {
  "use strict";

  // ------------------------------------------------------------------
  // Utility
  // ------------------------------------------------------------------

  const $ = (sel, root = document) => root.querySelector(sel);
  const $$ = (sel, root = document) => Array.from(root.querySelectorAll(sel));

  const ICON = (name, cls = "") =>
    `<svg class="icon ${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><use href="#i-${name}"></use></svg>`;

  const ICON_3D = new Set(["smart", "junk", "largeFiles", "duplicates", "applications", "privacy", "malware", "diskHealth", "phone", "recovery", "settings"]);
  const icon3D = (name, cls = "") =>
    `<img class="icon-3d ${cls}" src="icons/${name}.png" alt="" draggable="false">`;

  const esc = (value) => String(value ?? "").replace(/[&<>"']/g, (c) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
  }[c]));

  const enc = (value) => encodeURIComponent(String(value ?? ""));
  const dec = (value) => decodeURIComponent(String(value ?? ""));

  let UI_LOCALE = "it-IT";
  let num = new Intl.NumberFormat(UI_LOCALE, { maximumFractionDigits: 1 });
  let int = new Intl.NumberFormat(UI_LOCALE, { maximumFractionDigits: 0 });

  function updateLocale() {
    const preference = S.snap?.language || "auto";
    const systemLocale = S.snap?.systemLanguage || navigator.languages?.[0] || navigator.language || "it";
    const language = preference === "auto" ? systemLocale : preference;
    UI_LOCALE = String(language).toLowerCase().startsWith("en") ? "en-US" : "it-IT";
    num = new Intl.NumberFormat(UI_LOCALE, { maximumFractionDigits: 1 });
    int = new Intl.NumberFormat(UI_LOCALE, { maximumFractionDigits: 0 });
  }

  function localized(text) {
    return window.CleanMyDeviceI18N?.translate(text, UI_LOCALE) ?? text;
  }

  function bytes(value) {
    const n = Number(value) || 0;
    if (n <= 0) return "0 MB";
    if (n >= 1e12) return `${num.format(n / 1e12)} TB`;
    if (n >= 1e9) return `${num.format(n / 1e9)} GB`;
    if (n >= 1e6) return `${num.format(n / 1e6)} MB`;
    if (n >= 1e3) return `${num.format(n / 1e3)} KB`;
    return `${Math.round(n)} B`;
  }

  function pct(value) {
    return `${Math.round(Math.max(0, Math.min(1, Number(value) || 0)) * 100)}%`;
  }

  function dateShort(iso) {
    if (!iso) return "—";
    try {
      return new Date(iso).toLocaleDateString(UI_LOCALE, { day: "numeric", month: "short", year: "numeric" });
    } catch { return "—"; }
  }

  function dateFull(iso) {
    if (!iso) return "Mai";
    try {
      return new Date(iso).toLocaleString(UI_LOCALE, { day: "numeric", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" });
    } catch { return "—"; }
  }

  function today() {
    const text = new Date().toLocaleDateString(UI_LOCALE, { weekday: "long", day: "numeric", month: "long" });
    return text.charAt(0).toUpperCase() + text.slice(1);
  }

  function send(command, payload = {}) {
    const handler = window.webkit?.messageHandlers?.app;
    if (handler) handler.postMessage({ command, payload });
  }

  window.addEventListener("error", (event) => {
    send("js-error", { message: event.message || "Errore JS", source: event.filename || "", line: event.lineno || 0, stack: event.error?.stack || "" });
  });
  window.addEventListener("unhandledrejection", (event) => {
    send("js-error", { message: String(event.reason?.message || event.reason || "Promise rejected"), stack: event.reason?.stack || "" });
  });

  // ------------------------------------------------------------------
  // State
  // ------------------------------------------------------------------

  const S = {
    snap: null,
    route: "dashboard",
    scanning: false,
    activeModule: null,
    progress: 0,
    status: "",
    lastScanSeen: null,
    selected: {
      junk: new Set(),
      privacy: new Set(),
      large: new Set(),
      duplicates: new Set(),
      recovery: new Set(),
      spacelens: new Set()
    },
    expanded: new Set(),
    dup: { cat: "all", vol: "all", verdict: "all", limit: 80 },
    large: { verdict: "all" },
    perf: { verdict: "all" },
    rec: { cats: new Set(), period: "all", from: "", to: "", q: "", limit: 200 },
    fileSearch: { name: "", nameMatch: "contains", fileType: "any", sizeTarget: "any", includeHidden: false, asAdmin: false, limit: 200, initialized: false, dirty: false },
    processMonitor: { rows: [], query: "", sort: "cpu", sortDirection: "desc", scope: "all", limit: 100, loaded: false, updatedAt: null },
    appSearch: "",
    diskUtility: { mode: "format", confirm: null, typed: "" },
    appSort: "size",
    pending: null,
    duplicatePreview: null,
    onboardingShown: false
  };

  const MODULE_META = {
    smart: { title: "Smart Scan", icon: "sparkles", tint: "violet", detail: "Tutto in una scansione" },
    junk: { title: "System Junk", icon: "trash", tint: "pink", detail: "Cache, log e cestino" },
    largeFiles: { title: "File grandi", icon: "drive", tint: "amber", detail: "Soglia e ultima apertura" },
    duplicates: { title: "Duplicati", icon: "copy", tint: "cyan", detail: "Confronto SHA-256" },
    applications: { title: "Applicazioni", icon: "grid", tint: "blue", detail: "App e residui" },
    privacy: { title: "Privacy", icon: "eye", tint: "mint", detail: "Browser e recenti" },
    malware: { title: "Malware", icon: "shield", tint: "danger", detail: "Adware e persistenza" },
    diskHealth: { title: "Salute disco", icon: "heart", tint: "blue", detail: "S.M.A.R.T. e capacità" },
    diskUtility: { title: "Utility disco", icon: "drive", tint: "blue", detail: "Formatta e crea partizioni" },
    phone: { title: "Telefono", icon: "phone", tint: "mint", detail: "Android, iPhone e backup" },
    recovery: { title: "Recupero file", icon: "recovery", tint: "violet", detail: "File eliminati" },
    errorCenter: { title: "Centro errori", icon: "warning", tint: "danger", detail: "Permessi e problemi" },
    spaceLens: { title: "Space Lens", icon: "disk", tint: "cyan", detail: "Mappa dello spazio" },
    performance: { title: "Prestazioni", icon: "bolt", tint: "amber", detail: "Avvio, memoria, manutenzione" },
    processMonitor: { title: "Monitor processi", icon: "cpu", tint: "cyan", detail: "CPU, memoria e processi attivi" },
    fileSearch: { title: "Ricerca file", icon: "search", tint: "violet", detail: "Trova i file con filtri avanzati" }
  };

  const NAV = [
    { section: "Panoramica", items: [{ route: "dashboard", label: "Dashboard", icon: "dashboard" }] },
    {
      section: "Pulizia", items: [
        { route: "junk", label: "System Junk", icon: "trash" },
        { route: "largeFiles", label: "File grandi", icon: "drive" },
        { route: "spaceLens", label: "Space Lens", icon: "disk" },
        { route: "duplicates", label: "Duplicati", icon: "copy" },
        { route: "applications", label: "Applicazioni", icon: "grid" }
      ]
    },
    { section: "Velocità", items: [
      { route: "performance", label: "Prestazioni", icon: "bolt" },
      { route: "processMonitor", label: "Monitor processi", icon: "cpu" }
    ] },
    {
      section: "Protezione", items: [
        { route: "privacy", label: "Privacy", icon: "eye" },
        { route: "malware", label: "Malware", icon: "shield" }
      ]
    },
    {
      section: "Dispositivi", items: [
        { route: "phone", label: "Telefono", icon: "phone" },
        { route: "diskHealth", label: "Salute disco", icon: "heart" },
        { route: "diskUtility", label: "Utility disco", icon: "drive" }
      ]
    },
    {
      section: "Strumenti", items: [
        { route: "errorCenter", label: "Centro errori", icon: "warning" },
        { route: "fileSearch", label: "Ricerca file", icon: "search" },
        { route: "recovery", label: "Recupero file", icon: "recovery" },
        { route: "settings", label: "Impostazioni", icon: "gear" }
      ]
    }
  ];

  // ------------------------------------------------------------------
  // Ricezione eventi dal backend Swift
  // ------------------------------------------------------------------

  window.cleanMyDevice = {
    navigate(route) { nav(route); },
    debug() {
      const main = document.querySelector("#main");
      return {
        route: S.route,
        locale: UI_LOCALE,
        scanning: S.scanning,
        active: S.activeModule,
        progress: S.progress,
        snap: !!S.snap,
        junk: !!S.snap?.junk,
        mainLength: main ? main.innerHTML.length : -1,
        scrollTop: main ? main.scrollTop : -1,
        head: main ? main.innerHTML.slice(0, 180) : ""
      };
    },
    receive(message) {
      if (!message || !message.type) return;
      if (message.type === "state") {
        S.snap = message.data;
        updateLocale();
        if (!S.fileSearch.initialized) {
          const saved = S.snap.fileSearchSettings || {};
          S.fileSearch.name = saved.name || "";
          S.fileSearch.nameMatch = saved.nameMatch || "contains";
          S.fileSearch.fileType = saved.fileType || "any";
          S.fileSearch.sizeTarget = saved.sizeTarget || "any";
          S.fileSearch.includeHidden = !!saved.includeHidden;
          S.fileSearch.asAdmin = !!saved.asAdmin;
          S.fileSearch.initialized = true;
        }
        S.scanning = !!S.snap.scanning;
        S.activeModule = S.snap.activeModule || null;
        S.progress = Number(S.snap.progress) || 0;
        S.status = S.snap.status || "";
        const stamp = S.snap.lastScan || "none";
        if (stamp !== S.lastScanSeen) {
          S.lastScanSeen = stamp;
          resetSelections();
        } else {
          syncSelections();
        }
        render();
        maybeShowOnboarding();
      } else if (message.type === "progress") {
        S.progress = Number(message.progress) || 0;
        S.status = message.status || "";
        updateProgressUI();
      } else if (message.type === "process-monitor-data") {
        S.processMonitor.rows = message.rows || [];
        S.processMonitor.updatedAt = message.updatedAt || null;
        S.processMonitor.loaded = true;
        updateProcessMonitorView();
      } else if (message.type === "scan-start") {
        S.scanning = true;
        S.activeModule = message.module || null;
        S.progress = 0;
        S.status = "Avvio scansione";
        const routeByModule = { smart: "smart", junk: "junk", largeFiles: "largeFiles", duplicates: "duplicates", applications: "applications", privacy: "privacy", malware: "malware", diskHealth: "diskHealth", phone: "phone", recovery: "recovery", spaceLens: "spaceLens", performance: "performance", fileSearch: "fileSearch" };
        if (routeByModule[message.module]) S.route = routeByModule[message.module];
        render();
        const main = document.querySelector("#main");
        if (main) main.scrollTop = 0;
      } else if (message.type === "toast") {
        showToast(message.text, message.style);
      } else if (message.type === "duplicate-preview") {
        if (!S.duplicatePreview || S.duplicatePreview.groupID !== message.groupID) return;
        S.duplicatePreview.loading = false;
        S.duplicatePreview.previews = message.previews || [];
        S.duplicatePreview.total = Number(message.total) || S.duplicatePreview.total;
          openModal(renderDuplicatePreviewModal(), true);
      }
    }
  };

  function defaultSelected(scope, item) {
    if (item.selectable === false) return false;
    if (typeof item.selected === "boolean") return item.selected;
    if (scope === "junk" || scope === "privacy") return item.riskLevel === 0;
    return false;
  }

  function resetSelections() {
    Object.keys(S.selected).forEach((scope) => {
      const set = new Set();
      scopeItems(scope).forEach((item) => {
        if (defaultSelected(scope, item)) set.add(item.id);
      });
      S.selected[scope] = set;
    });
  }

  function syncSelections() {
    const valid = {
      junk: new Set(scopeItems("junk").map((x) => x.id)),
      privacy: new Set(scopeItems("privacy").map((x) => x.id)),
      large: new Set(scopeItems("large").map((x) => x.id)),
      duplicates: new Set(scopeItems("duplicates").map((x) => x.id)),
      recovery: new Set(scopeItems("recovery").map((x) => x.id))
    };
    Object.keys(S.selected).forEach((scope) => {
      S.selected[scope] = new Set([...S.selected[scope]].filter((id) => valid[scope].has(id)));
    });
  }

  // ------------------------------------------------------------------
  // Sidebar
  // ------------------------------------------------------------------

  function volume() {
    const list = S.snap?.volumes || [];
    return list.find((v) => v.isBoot) || list[0] || null;
  }

  function badgeFor(route) {
    const s = S.snap || {};
    switch (route) {
      case "junk": return s.junk?.itemCount || 0;
      case "duplicates": return s.duplicates?.length || 0;
      case "applications": return s.apps?.length || 0;
      case "privacy": return s.privacy?.length || 0;
      case "malware": return s.malware?.findings?.length || 0;
      case "phone": return (s.phone?.devices?.length || 0) + (s.phone?.backups?.length || 0);
      case "recovery": return s.recovery?.candidates?.length || 0;
      case "performance": return (s.performance?.items || []).filter((x) => !x.programExists).length;
      case "errorCenter": return (s.diagnostics || []).length;
      default: return 0;
    }
  }

  function renderSidebar() {
    const s = S.snap || {};
    const vol = volume();
    const smartLabel = S.scanning ? `Scansione ${pct(S.progress)}` : "Smart Scan";
    const nav = NAV.map((group) => `
      <div class="nav-section">
        <div class="nav-title">${esc(group.section)}</div>
        ${group.items.map((item) => {
          const badge = badgeFor(item.route);
          return `<button class="nav-item ${S.route === item.route ? "active" : ""}" data-action="nav" data-route="${item.route}">
            ${ICON(item.icon)}
            <span>${esc(item.label)}</span>
            ${badge ? `<span class="badge">${badge > 99 ? "99+" : badge}</span>` : ""}
          </button>`;
        }).join("")}
      </div>`).join("");

    const storage = vol ? `
      <button class="storage-card" data-action="nav" data-route="diskHealth">
        <div class="storage-head">
          ${ICON("drive")}
          <span class="storage-name">${esc(vol.name || "Disco")}</span>
          <span class="storage-pct">${pct(vol.usedRatio)}</span>
        </div>
        <div class="storage-bar"><i style="width:${Math.max(3, Math.min(100, (vol.usedRatio || 0) * 100))}%"></i></div>
        <div class="storage-note">${bytes(vol.free)} liberi di ${bytes(vol.total)}</div>
      </button>` : `
      <div class="storage-card">
        <div class="storage-head">${ICON("drive")}<span class="storage-name">Calcolo spazio…</span></div>
        <div class="storage-bar"><i style="width:8%"></i></div>
      </div>`;

    $("#sidebar").innerHTML = `
      <button class="brand" data-action="nav" data-route="dashboard">
        <span class="brand-mark">${ICON("sparkles")}</span>
        <span class="brand-text">
          <span class="brand-title">CleanMyDevice</span>
          <span class="brand-sub">Tutto in uno</span>
        </span>
      </button>

      <button class="smart-btn" data-action="scan" data-module="smart" ${S.scanning ? "disabled" : ""}>
        ${ICON("sparkles")}
        <span class="smart-label">${smartLabel}</span>
        ${ICON("arrow-right")}
      </button>

      <div class="nav">${nav}</div>
      <div class="sidebar-spacer"></div>
      ${storage}
      <div class="sidebar-footer">
        <span class="dot"></span>
        <span>v${esc(s.version || "1.0")} · clean-room</span>
        <span class="spacer"></span>
        <span>${s.permission ? "FDA" : "Locale"}</span>
      </div>`;
  }

  // ------------------------------------------------------------------
  // Render principale
  // ------------------------------------------------------------------

  function render() {
    if (!S.snap) {
      $("#main").innerHTML = `<div class="page"><div class="empty"><div class="empty-orb">${ICON("sparkles")}</div><h3>Preparazione…</h3><p>Sto collegando l'interfaccia al motore di scansione.</p></div></div>`;
      return;
    }
    document.body.classList.toggle("scanning", S.scanning);
    renderSidebar();
    let html = "";
    switch (S.route) {
      case "dashboard": html = renderDashboard(); break;
      case "smart": html = renderSmart(); break;
      case "junk": html = renderJunk(); break;
      case "largeFiles": html = renderLarge(); break;
      case "duplicates": html = renderDuplicates(); break;
      case "applications": html = renderApps(); break;
      case "privacy": html = renderPrivacy(); break;
      case "malware": html = renderMalware(); break;
      case "diskHealth": html = renderDisk(); break;
      case "diskUtility": html = renderDiskUtility(); break;
      case "phone": html = renderPhone(); break;
      case "recovery": html = renderRecovery(); break;
      case "errorCenter": html = renderErrorCenter(); break;
      case "spaceLens": html = renderSpaceLens(); break;
      case "performance": html = renderPerformance(); break;
      case "processMonitor": html = renderProcessMonitor(); break;
      case "fileSearch": html = renderFileSearch(); break;
      case "settings": html = renderSettings(); break;
      default: html = renderDashboard();
    }
    $("#main").innerHTML = `<div class="page">${html}</div>`;
    document.documentElement.lang = UI_LOCALE.startsWith("en") ? "en" : "it";
    window.CleanMyDeviceI18N?.apply(document.body, UI_LOCALE);
    updateProgressUI();
  }

  function nav(route) {
    S.route = route;
    render();
    $("#main").scrollTop = 0;
    if (route === "processMonitor") send("process-monitor-refresh");
    if (route === "diskUtility") send("disk-utility-refresh");
  }

  // ------------------------------------------------------------------
  // Frammenti comuni
  // ------------------------------------------------------------------

  function pageHead(eyebrow, title, subtitle, actions = "") {
    const meta = MODULE_META[S.route] || (S.route === "settings"
      ? { icon: "gear", tint: "violet" }
      : { icon: "sparkles", tint: "violet" });
    const artKey = S.route === "dashboard" ? "smart" : S.route === "settings" ? "settings" : S.route;
    const has3D = ICON_3D.has(artKey);
    const mark = has3D ? icon3D(artKey) : ICON(meta.icon);
    return `<div class="page-head">
      <div class="page-head-main">
        <span class="page-icon icon-tile ${has3D ? "icon-tile-3d" : "tint-" + meta.tint}">${mark}</span>
        <div class="page-head-copy">
          <div class="eyebrow">${esc(eyebrow)}</div>
          <h1>${esc(title)}</h1>
          <p class="page-sub">${esc(subtitle)}</p>
        </div>
      </div>
      <div class="page-ghost">${ICON(meta.icon)}</div>
      <div class="head-actions">${actions}</div>
    </div>`;
  }

  function scanButton(module, label = "Scansiona") {
    if (S.scanning) {
      if (S.activeModule === module) {
        return `<button class="btn secondary small" data-action="cancel">${ICON("x")} Annulla</button>`;
      }
      return `<button class="btn secondary small" disabled>${ICON("clock")} In corso…</button>`;
    }
    return `<button class="btn small" data-action="scan" data-module="${module}">${ICON("refresh")} ${esc(label)}</button>`;
  }

  function permissionBanner() {
    if (S.snap?.permission) return "";
    return `<div class="banner amber" style="margin-bottom:14px">
      ${ICON("lock")}
      <div><strong>Accesso completo al disco non concesso.</strong> Alcune cartelle di sistema resteranno escluse.
      <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri Impostazioni</button>
      <button class="btn ghost" data-action="permission-check" style="margin-left:2px">Ricontrolla</button>
      <button class="btn ghost" data-action="relaunch" style="margin-left:2px">Riavvia app</button></div>
    </div>`;
  }

  function progressCard(module) {
    if (!S.scanning || S.activeModule !== module) return "";
    return `<div class="card progress-card">
      <span class="spinner"></span>
      <div class="progress-main">
        <div style="display:flex;align-items:center;gap:10px">
          <div class="progress-text" id="scan-status">${esc(S.status || "Scansione in corso")}</div>
          <span class="progress-pct" id="scan-percent">${pct(S.progress)}</span>
        </div>
        <div class="progress-track"><div class="progress-fill" id="scan-bar" style="width:${S.progress * 100}%"></div></div>
      </div>
      <button class="btn secondary small" data-action="cancel">Annulla</button>
    </div>`;
  }

  function emptyState(symbol, title, message, action = "", tint = "violet") {
    return `<div class="card empty">
      <div class="empty-orb tint-${tint}">${ICON(symbol)}</div>
      <h3>${esc(title)}</h3>
      <p>${esc(message)}</p>
      ${action}
    </div>`;
  }

  function statusPill(text, tone = "gray", solid = false) {
    return `<span class="pill ${tone} ${solid ? "solid" : ""}">${esc(text)}</span>`;
  }

  const VERDICT_TONE = { recommended: "mint", review: "amber", avoid: "danger" };
  const VERDICT_ICON = { recommended: "check", review: "eye", avoid: "lock" };
  function adviceBadges(advice) {
    if (!advice) return "";
    const owner = statusPill(advice.isSystem ? `${advice.owner} · sistema` : advice.owner, advice.isSystem ? "gray" : "blue");
    return `${owner}<span class="pill ${VERDICT_TONE[advice.verdict]} advice-pill" title="${esc(advice.reason)}">${ICON(VERDICT_ICON[advice.verdict], "pill-ico")}${esc(advice.verdictTitle)}</span>`;
  }
  function adviceReason(advice) {
    return advice ? `<span class="row-advice ${advice.verdict}">${esc(advice.reason)}</span>` : "";
  }
  const VERDICTS = [["recommended", "Consigliati"], ["review", "Da valutare"], ["avoid", "Meglio evitare"]];

  function groupBytes(group) {
    if (group.total != null) return group.total;
    return (group.items || []).reduce((a, x) => a + (x.size || 0), 0);
  }

  function moduleCard(module, value, detail, badge = "") {
    const meta = MODULE_META[module];
    const has3D = ICON_3D.has(module);
    const mark = has3D ? icon3D(module) : ICON(meta.icon);
    return `<button class="module-card module-${meta.tint}" data-action="nav" data-route="${module}">
      <div class="module-top">
        <span class="icon-tile ${has3D ? "icon-tile-3d" : "tint-" + meta.tint}">${mark}</span>
        <span class="module-arrow">${ICON("external")}</span>
      </div>
      <div class="module-body">
        <div class="module-name">${esc(meta.title)} ${badge ? `<span class="pill ${meta.tint}">${esc(badge)}</span>` : ""}</div>
        <div class="module-value">${esc(value)}</div>
        <div class="module-detail">${esc(detail)}</div>
      </div>
    </button>`;
  }

  function metric(iconName, tint, value, label) {
    return `<div class="metric">
      <span class="metric-ico tint-${tint}">${ICON(iconName)}</span>
      <span><span class="metric-value">${esc(value)}</span><br><span class="metric-label">${esc(label)}</span></span>
    </div>`;
  }

  // ------------------------------------------------------------------
  // Dashboard
  // ------------------------------------------------------------------

  function ring(progress, value, label, caption, live = false) {
    const r = 100;
    const circumference = 2 * Math.PI * r;
    const offset = circumference * (1 - Math.max(0.015, Math.min(1, progress)));
    return `<div class="ring-wrap">
      <svg class="ring-svg" viewBox="0 0 240 240">
        <circle class="ring-aura" cx="120" cy="120" r="${r}"></circle>
        <circle class="ring-track" cx="120" cy="120" r="${r}"></circle>
        <circle class="ring-progress" id="hero-ring-progress" cx="120" cy="120" r="${r}"
          stroke-dasharray="${circumference.toFixed(2)}" stroke-dashoffset="${offset.toFixed(2)}"></circle>
      </svg>
      <div class="ring-orbit"><i></i><i></i><i></i></div>
      <div class="ring-center">
        <div class="ring-cap">${esc(caption)}</div>
        <div class="ring-value" id="ring-value">${esc(value)}</div>
        <div class="ring-label" id="ring-label">${esc(label)}</div>
        ${live ? `<div class="ring-live" id="scan-live"><span class="pulse"></span><span id="scan-live-text">In corso</span></div>` : ""}
      </div>
    </div>`;
  }

  function miniRing(progress, value, label) {
    const size = 72, r = 30, c = 2 * Math.PI * r;
    const offset = c * (1 - Math.max(0, Math.min(1, progress)));
    return `<div class="summary-ring">
      <svg width="${size}" height="${size}" viewBox="0 0 72 72">
        <circle class="ring-track" cx="36" cy="36" r="${r}"></circle>
        <circle class="ring-progress" cx="36" cy="36" r="${r}" stroke-dasharray="${c.toFixed(2)}" stroke-dashoffset="${offset.toFixed(2)}"></circle>
      </svg>
      <div class="summary-center"><b>${esc(value)}</b><span>${esc(label)}</span></div>
    </div>`;
  }

  function healthRing(score, size = 72) {
    const r = size / 2 - 6;
    const c = 2 * Math.PI * r;
    const offset = c * (1 - Math.max(0, Math.min(100, score)) / 100);
    const color = score >= 80 ? "#35d6a4" : score >= 55 ? "#ffb84d" : "#ff5d5d";
    return `<svg width="${size}" height="${size}" viewBox="0 0 ${size} ${size}" style="transform:rotate(-90deg)">
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="rgba(27,27,36,.06)" stroke-width="7"></circle>
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-width="7" stroke-linecap="round"
        stroke-dasharray="${c.toFixed(2)}" stroke-dashoffset="${offset.toFixed(2)}"></circle>
    </svg>`;
  }

  function smartReclaimable() {
    const s = S.snap || {};
    const junkSafe = s.junk?.safeSize || 0;
    const privacySafe = (s.privacy || []).filter((x) => x.riskLevel === 0).reduce((a, x) => a + x.size, 0);
    return junkSafe + privacySafe;
  }

  function renderDashboard() {
    const s = S.snap;
    const vol = volume();
    const reclaim = smartReclaimable();
    const gaugeProgress = S.scanning ? S.progress : (s.lastScan ? 1 : 0.94);
    const gaugeValue = S.scanning ? pct(S.progress) : (reclaim > 0 ? bytes(reclaim) : (s.lastScan ? "0 MB" : "Pronto"));
    const gaugeLabel = S.scanning ? (S.status || "Scansione in corso") : (reclaim > 0 ? "recuperabili" : (s.lastScan ? "Nessun file da pulire" : "Avvia Smart Scan"));

    const junkValue = s.junk ? bytes(s.junk.total) : "Analizza";
    const largeValue = (s.large?.length || 0) > 0 ? `${s.large.length} file` : "Analizza";
    const dupValue = (s.duplicates?.length || 0) > 0 ? `${s.duplicates.length} gruppi` : "Analizza";
    const appsValue = (s.apps?.length || 0) > 0 ? `${s.apps.length} app` : "Inventario";
    const privacyValue = (s.privacy?.length || 0) > 0 ? bytes((s.privacy || []).reduce((a, x) => a + x.size, 0)) : "Analizza";
    const malwareValue = s.malware ? ((s.malware.findings?.length || 0) > 0 ? `${s.malware.findings.length} sospetti` : "Nessun rischio") : "Analizza";
    const diskValue = vol ? (vol.healthLabel || "—") : "Analizza";
    const phoneValue = s.phone ? (((s.phone.devices?.length || 0) + (s.phone.backups?.length || 0)) > 0 ? `${s.phone.devices.length} device` : "Nessun device") : "Collega";
    const recoveryValue = (s.recovery?.candidates?.length || 0) > 0 ? `${s.recovery.candidates.length} file` : "Apri";

    const lowSpace = vol && vol.total > 0 && vol.free < vol.total * 0.10;
    const lowSpaceBanner = lowSpace
      ? `<div class="banner amber" style="margin-bottom:14px">${ICON("warning")}<div><strong>Spazio quasi esaurito.</strong> Restano ${bytes(vol.free)} su ${bytes(vol.total)}. Avvia Smart Scan per liberare cache e file temporanei.</div></div>`
      : "";

    const device = s.phone?.devices?.[0];
    const deviceCard = `<div class="card pad">
      <div class="section-head" style="margin:0 0 12px">
        <div><div class="section-title">Dispositivo</div><div class="section-sub">Telefono collegato</div></div>
        <button class="btn ghost" data-action="nav" data-route="phone">Apri</button>
      </div>
      ${device ? `<div style="display:flex;align-items:center;gap:12px">
        <span class="icon-tile tint-mint" style="width:44px;height:44px;border-radius:12px">${ICON("phone")}</span>
        <div style="min-width:0">
          <div style="font-size:13px;font-weight:650;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(device.name)}</div>
          <div class="summary-sub">${esc(device.osVersion)} · ${esc(device.connectionLabel)}</div>
        </div>
      </div>
      ${device.storageTotal > 0 ? `<div class="progress-track" style="margin-top:12px"><div class="progress-fill" style="width:${Math.min(100, (device.usedRatio || 0) * 100)}%;background:linear-gradient(90deg,#35d6a4,#38c6f4)"></div></div>
      <div class="summary-sub" style="margin-top:5px">${bytes(device.storageFree)} liberi di ${bytes(device.storageTotal)}</div>` : ""}`
      : `<div style="display:flex;align-items:center;gap:12px">
        <span class="icon-tile tint-violet" style="width:44px;height:44px;border-radius:12px">${ICON("cable")}</span>
        <div><div style="font-size:13px;font-weight:650">Nessun telefono</div><div class="summary-sub">Collega Android o iPhone via USB</div></div>
      </div>`}
    </div>`;

    const storageCard = `<div class="card pad">
      <div class="section-head" style="margin:0 0 12px">
        <div><div class="section-title">Spazio disco</div><div class="section-sub">Volume di avvio</div></div>
        <button class="btn ghost" data-action="nav" data-route="diskHealth">Dettagli</button>
      </div>
      ${vol ? `<div style="display:flex;align-items:center;gap:14px">
        <div style="position:relative;width:58px;height:58px;flex:0 0 auto">${healthRing(vol.healthScore, 58)}<div style="position:absolute;inset:0;display:grid;place-items:center;font-family:ui-rounded,sans-serif;font-size:13px;font-weight:700">${vol.healthScore}</div></div>
        <div style="flex:1;min-width:0">
          <div style="font-size:13px;font-weight:650;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(vol.name)}</div>
          <div class="summary-sub">${bytes(vol.free)} liberi di ${bytes(vol.total)}</div>
          <div class="progress-track" style="margin-top:7px"><div class="progress-fill" style="width:${Math.min(100, (vol.usedRatio || 0) * 100)}%"></div></div>
        </div>
      </div>` : `<div class="summary-sub">Lettura dei volumi in corso…</div>`}
    </div>`;

    const lastScan = s.lastScan ? dateFull(s.lastScan) : null;
    const report = s.lastReport;
    const activity = `<div class="card pad">
      <div class="section-head" style="margin:0 0 10px">
        <div><div class="section-title">Ultima attività</div><div class="section-sub">Cosa è successo sul Mac</div></div>
        <button class="btn ghost" data-action="open-log">Apri log</button>
      </div>
      <div class="stack" style="gap:7px">
        ${lastScan ? `<div class="dotline">${ICON("recovery")} <b style="color:var(--text)">Ultima scansione</b> ${esc(lastScan)}</div>` : ""}
        ${report ? `<div class="dotline">${ICON("check")} <b style="color:var(--text)">Ultima operazione</b> ${esc(report.summary)}</div>` : ""}
        ${!lastScan && !report ? `<div class="summary-sub">Ancora nessuna attività. Avvia Smart Scan per iniziare.</div>` : ""}
      </div>
    </div>`;

    return `${pageHead("Panoramica", `Ciao, ${(s.userName || "ciao").split(" ")[0]}`, `${today()} · Il tuo Mac ha bisogno di una rinfrescata?`,
      `<button class="btn small" data-action="scan" data-module="smart" ${S.scanning ? "disabled" : ""}>${ICON("sparkles")} ${s.lastScan ? "Ripeti scansione" : "Smart Scan"}</button>
       <button class="icon-btn" data-action="nav" data-route="settings">${ICON("gear")}</button>`)}
      ${permissionBanner()}
      ${lowSpaceBanner}
      <section class="card hero" style="margin-bottom:18px">
        ${ring(gaugeProgress, gaugeValue, gaugeLabel, "Spazio recuperabile", S.scanning)}
        <div class="hero-copy">
          <div class="hero-top">
            ${statusPill(S.scanning ? "SCANSIONE" : "STATO MAC", S.scanning ? "pink" : "mint")}
            ${s.lastScan ? `<span class="summary-sub">Ultima: ${esc(dateFull(s.lastScan))}</span>` : ""}
          </div>
          <h2>${S.scanning ? "Sto analizzando il Mac." : "Fai <span class=\"grad-text\">respirare</span> il tuo Mac."}</h2>
          <p>${S.scanning ? "Cache, file grandi, privacy e protezione: pochi secondi e avrai il quadro completo." : "Un'unica scansione per liberare spazio, proteggere i dati e tenere sotto controllo ogni dispositivo."}</p>
          <div class="metric-row">
            ${metric("drive", "cyan", vol ? bytes(vol.free) : "—", "Spazio libero")}
            ${metric("trash", "pink", bytes(s.junk?.total || 0), "File temporanei")}
            ${metric("shield", (s.malware?.findings?.length || 0) > 0 ? "amber" : "mint", s.malware ? String(s.malware.findings.length) : "—", "Minacce")}
          </div>
          <div class="hero-actions">
            <button class="btn" data-action="scan" data-module="smart" ${S.scanning ? "disabled" : ""}>${ICON("sparkles")} ${S.scanning ? "Scansione in corso…" : "Avvia Smart Scan"}</button>
            <button class="btn secondary" data-action="nav" data-route="junk">Vedi dettagli</button>
            <button class="btn secondary" data-action="scan" data-module="performance" ${S.scanning ? "disabled" : ""}>${ICON("bolt")} Analizza prestazioni</button>
          </div>
        </div>
      </section>

      <div class="section-head"><div><div class="section-title">Strumenti</div><div class="section-sub">Tutto ciò che serve, in un unico posto</div></div><button class="btn ghost" data-action="scan" data-module="smart">Smart Scan</button></div>
      <div class="module-grid" style="margin-bottom:18px">
        ${moduleCard("junk", junkValue, "Cache, log e cestino", s.junk?.itemCount ? String(s.junk.itemCount) : "")}
        ${moduleCard("largeFiles", largeValue, `Soglia ${bytes(s.largeMinSize || 100_000_000)}`)}
        ${moduleCard("duplicates", dupValue, "Confronto SHA-256")}
        ${moduleCard("applications", appsValue, "App e residui")}
        ${moduleCard("privacy", privacyValue, "Browser e recenti")}
        ${moduleCard("malware", malwareValue, "Adware e persistenza", (s.malware?.findings?.length || 0) > 0 ? String(s.malware.findings.length) : "")}
        ${moduleCard("diskHealth", diskValue, "S.M.A.R.T. e capacità")}
        ${moduleCard("phone", phoneValue, "Android, iPhone e backup")}
        ${moduleCard("recovery", recoveryValue, "File eliminati")}
        ${moduleCard("spaceLens", s.spaceLens ? bytes(s.spaceLens.rootSize) : "Apri", "Mappa dello spazio")}
        ${moduleCard("performance", (s.performance?.items || []).length ? `${(s.performance.items || []).length} avvii` : "Apri", "Avvio e memoria")}
      </div>

      <div class="grid-2" style="margin-bottom:14px">${deviceCard}${storageCard}</div>
      ${activity}
      <div class="dotline" style="margin-top:14px;padding:0 4px">${ICON("sparkle")} <span>Suggerimento: esegui Smart Scan una volta a settimana e tieni d'occhio i backup iOS locali, spesso tra i file più pesanti.</span></div>`;
  }

  // ------------------------------------------------------------------
  // Smart Scan
  // ------------------------------------------------------------------

  function smartReviewHTML() {
    const s = S.snap || {};
    const junkGroups = s.junk?.groups || [];
    const privacy = privacyGroups();
    const large = s.large || [];
    const selected = selectedInfo("smart");
    const totalSize = scopeItems("smart").reduce((sum, item) => sum + (item.size || 0), 0);
    const group = (scope, title, explanation, symbol, accent, items, id) => ({
      id, title, explanation, symbol, accent, items,
      total: items.reduce((sum, item) => sum + (item.size || 0), 0)
    });
    const largeGroups = large.length ? [group("large", "File grandi", "File personali oltre la soglia scelta nello Smart Scan", "drive", "amber", large, "smart-large")] : [];
    const section = (title, detail, scope, groups) => `<section class="smart-result-section">
      <div class="section-head"><div><div class="section-title">${esc(title)}</div><div class="section-sub">${esc(detail)}</div></div>
      <button class="btn ghost small" data-action="nav" data-route="${scope === "junk" ? "junk" : scope === "privacy" ? "privacy" : "largeFiles"}">Apri strumento</button></div>
      ${groups.length ? `<div class="stack">${groups.map((item) => groupCard(scope, item, true)).join("")}</div>` : `<div class="card empty-inline">${ICON("check")} Nessun elemento trovato in questa sezione.</div>`}
    </section>`;
    return `<div class="section-head" id="smart-results"><div><div class="section-title">Risultati dettagliati</div><div class="section-sub">Tutti gli elementi trovati, raggruppati per sezione</div></div>
      <div class="summary-actions"><button class="btn secondary small" data-action="select-all" data-scope="smart" data-value="true">Seleziona tutto</button><button class="btn ghost small" data-action="select-all" data-scope="smart" data-value="false">Deseleziona</button></div></div>
      <div class="card summary smart-summary">
        ${miniRing(totalSize ? selected.size / totalSize : 0, bytes(totalSize), "totali")}
        <div class="summary-main"><div class="summary-title">${selected.count} selezionati · ${bytes(selected.size)}</div><div class="summary-sub">Cache sicure preselezionate; cronologia e cookie richiedono una tua selezione esplicita.</div></div>
      </div>
      ${section("System Junk", `${junkGroups.reduce((sum, item) => sum + (item.items || []).length, 0)} elementi`, "junk", junkGroups)}
      ${section("Privacy e browser", `${privacy.reduce((sum, item) => sum + (item.items || []).length, 0)} elementi`, "privacy", privacy)}
      ${section("File grandi", `${large.length} elementi`, "large", largeGroups)}
      ${cleanupActionBar("smart")}`;
  }

  function renderSmart() {
    const s = S.snap;
    const reclaim = smartReclaimable();
    const progress = S.scanning ? S.progress : (s.lastScan ? 1 : 0.94);
    const value = S.scanning ? pct(S.progress) : (reclaim > 0 ? bytes(reclaim) : (s.lastScan ? "0 MB" : "Pronto"));
    const label = S.scanning ? (S.status || "Scansione in corso") : (reclaim > 0 ? "recuperabili" : (s.lastScan ? "Nessun file da pulire" : "Avvia Smart Scan"));

    const stat = (iconName, tint, valueText, title, detail) => `<div class="card pad">
      <span class="icon-tile sm tint-${tint}">${ICON(iconName)}</span>
      <div class="module-value" style="margin-top:10px">${esc(valueText)}</div>
      <div style="font-size:11.5px;font-weight:650;margin-top:2px">${esc(title)}</div>
      <div class="module-detail">${esc(detail)}</div>
    </div>`;

    const checklist = `<div class="card pad">
      <div class="section-title">Cosa controlla Smart Scan</div>
      <div class="grid-2" style="margin-top:12px;gap:10px">
        ${[["trash", "Cache, log e cestino"], ["drive", "File grandi oltre 500 MB"], ["eye", "Cronologie e cache browser"], ["shield", "Adware e agenti di avvio"], ["heart", "Spazio e salute del disco"], ["phone", "Backup iOS e dispositivi"]].map(([ic, text]) => `<div class="dotline">${ICON(ic)} ${esc(text)}</div>`).join("")}
      </div>
    </div>`;

    return `${pageHead("Tutto in uno", "Smart Scan", "Pulizia, protezione e spazio: un solo percorso guidato.", scanButton("smart", s.lastScan ? "Ripeti" : "Avvia"))}
      ${permissionBanner()}
      ${progressCard("smart")}
      <section class="card hero" style="margin-bottom:18px">
        ${ring(progress, value, label, "Smart Scan", S.scanning)}
        <div class="hero-copy">
          <h2>${S.scanning ? "Un attimo di pazienza." : (s.lastScan ? "Il quadro è pronto." : "Iniziamo da qui.")}</h2>
          <p>${S.scanning ? "Sto leggendo cache, file grandi, dati dei browser e persistenza. Puoi annullare in qualsiasi momento." : "Smart Scan combina System Junk, file grandi, privacy e controllo malware in un'unica analisi non distruttiva."}</p>
          <div class="hero-actions">
            ${!S.scanning && s.lastScan ? `<button class="btn" data-action="smart-results">${ICON("list")} Rivedi risultati</button>` : ""}
            ${!S.scanning && !s.lastScan ? `<button class="btn" data-action="scan" data-module="smart">${ICON("sparkles")} Avvia Smart Scan</button>` : ""}
          </div>
          ${s.lastScan ? `<div class="dotline">${ICON("clock")} Ultima scansione: ${esc(dateFull(s.lastScan))}</div>` : ""}
        </div>
      </section>
      <div class="grid-3" style="margin-bottom:18px">
        ${stat("trash", "pink", s.junk ? bytes(s.junk.total) : "—", "System Junk", "Cache, log, cestino")}
        ${stat("drive", "amber", s.large ? String(s.large.length) : "—", "File grandi", "Oltre 500 MB nello Smart Scan")}
        ${stat("eye", "mint", s.privacy ? bytes(s.privacy.reduce((a, x) => a + x.size, 0)) : "—", "Privacy", "Browser e recenti")}
      </div>
      ${s.lastScan ? smartReviewHTML() : ""}
      ${!s.lastScan && !S.scanning ? checklist : ""}`;
  }

  // ------------------------------------------------------------------
  // Scope / selezione
  // ------------------------------------------------------------------

  function scopeItems(scope) {
    const s = S.snap || {};
    if (scope === "smart") return [...scopeItems("junk"), ...scopeItems("privacy"), ...scopeItems("large")];
    if (scope === "junk") return (s.junk?.groups || []).flatMap((g) => g.items || []);
    if (scope === "privacy") return s.privacy || [];
    if (scope === "large") return s.large || [];
    if (scope === "duplicates") {
      return (s.duplicates || []).flatMap((g) => (g.files || []).map((f) => ({
        id: f.path,
        name: f.name,
        path: f.path,
        size: g.size,
        riskLevel: 1,
        permanent: false,
        selectable: f.path !== g.keep,
        selected: false,
        kind: "file",
        detail: "Copia identica",
        category: "Duplicati"
      })));
    }
    if (scope === "spacelens") {
      return (s.spaceLens?.items || []).filter((x) => !x.isRest).map((x) => ({
        id: x.path, name: x.name, path: x.path, size: x.size, riskLevel: 1, permanent: false,
        selectable: x.advice?.verdict !== "avoid", kind: "file", detail: x.path, category: "Space Lens"
      }));
    }
    if (scope === "recovery") {
      return (s.recovery?.candidates || []).map((c) => ({
        id: c.id,
        name: c.name,
        path: c.source,
        size: c.size,
        riskLevel: 0,
        permanent: false,
        selectable: true,
        kind: "file",
        detail: c.note,
        category: c.categoryTitle,
        originalPath: c.originalPath
      }));
    }
    return [];
  }

  function selectedInfo(scope) {
    const all = scopeItems(scope);
    const sel = scope === "smart"
      ? ["junk", "privacy", "large"].flatMap((part) => scopeItems(part).filter((x) => S.selected[part].has(x.id)))
      : all.filter((x) => S.selected[scope].has(x.id));
    return {
      count: sel.length,
      size: sel.reduce((a, x) => a + (x.size || 0), 0),
      permanent: sel.some((x) => x.permanent),
      items: sel,
      total: all.length
    };
  }

  function actionBar(scope, label, action = "clean-open", extra = "") {
    const info = selectedInfo(scope);
    if (!info.count) return "";
    return `<div class="action-bar">
      <span class="icon-tile sm tint-${info.permanent ? "danger" : "violet"}">${ICON(info.permanent ? "trash" : "sparkles")}</span>
      <div class="action-info"><div class="action-count">${info.count} selezionati</div><div class="action-size">${bytes(info.size)}</div></div>
      ${extra}<button class="btn ${info.permanent ? "danger" : ""}" data-action="${action}" data-scope="${scope}">${ICON(action === "recovery-recover" ? "recovery" : "trash")} ${esc(label)}</button>
    </div>`;
  }

  function cleanupActionBar(scope) {
    const info = selectedInfo(scope);
    if (!info.count) return "";
    const onlyTrashItems = info.items.every((item) => item.permanent);
    return `<div class="action-bar cleanup-action-bar">
      <span class="icon-tile sm tint-${onlyTrashItems ? "danger" : "violet"}">${ICON(onlyTrashItems ? "trash" : "sparkles")}</span>
      <div class="action-info"><div class="action-count">${info.count} selezionati</div><div class="action-size">${bytes(info.size)}</div></div>
      <div class="cleanup-actions">
        ${onlyTrashItems ? "" : `<button class="btn secondary" data-action="clean-open" data-scope="${scope}" data-mode="trash">Sposta nel Cestino</button>`}
        <button class="btn danger" data-action="clean-open" data-scope="${scope}" data-mode="permanent">Elimina definitivamente</button>
      </div>
    </div>`;
  }

  function toggleRow(scope, id) {
    const set = S.selected[scope];
    if (set.has(id)) set.delete(id); else set.add(id);
    render();
  }

  function selectAll(scope, value) {
    const scopes = scope === "smart" ? ["junk", "privacy", "large"] : [scope];
    for (const part of scopes) {
      const set = S.selected[part];
      const items = scopeItems(part).filter((x) => x.selectable !== false);
      if (value) items.forEach((x) => set.add(x.id));
      else items.forEach((x) => set.delete(x.id));
    }
    render();
  }

  function selectSafe(scope) {
    const set = S.selected[scope];
    set.clear();
    scopeItems(scope).filter((x) => x.selectable !== false && x.riskLevel === 0).forEach((x) => set.add(x.id));
    render();
  }

  // ------------------------------------------------------------------
  // Righe
  // ------------------------------------------------------------------

  function fileVisual(item) {
    const ext = (item.name || "").split(".").pop().toLowerCase();
    if (item.kind === "application") return ["app", "blue"];
    if (item.kind === "cache") return ["drive", "violet"];
    if (item.kind === "log") return ["doc", "cyan"];
    if (item.kind === "trash") return ["trash", "pink"];
    if (item.kind === "backup") return ["drive", "amber"];
    if (item.kind === "launchAgent") return ["gear", "danger"];
    if (item.kind === "browserData") return ["eye", "mint"];
    if (["jpg", "jpeg", "png", "gif", "heic", "webp"].includes(ext)) return ["photo", "violet"];
    if (["mp4", "mov", "m4v"].includes(ext)) return ["film", "pink"];
    if (ext === "pdf") return ["doc", "amber"];
    if (["zip", "rar", "7z", "dmg"].includes(ext)) return ["archive", "amber"];
    if (["mp3", "wav", "aiff", "m4a"].includes(ext)) return ["film", "cyan"];
    if (["sqlite", "db"].includes(ext)) return ["database", "cyan"];
    return ["doc", "violet"];
  }

  function riskPill(item) {
    if (item.permanent) return statusPill("Definitivo", "danger");
    if (item.riskLevel === 1) return statusPill("Da rivedere", "amber");
    if (item.riskLevel === 2) return statusPill("Protetto", "gray");
    return "";
  }

  function itemRow(scope, item, showCheck = true) {
    const checked = S.selected[scope].has(item.id);
    const [ic, tint] = fileVisual(item);
    const selectable = item.selectable !== false;
    const rowDetail = [item.detail, item.path].filter(Boolean).join(" · ");
    return `<div class="row">
      ${showCheck ? `<button class="check ${checked ? "on" : ""}" ${selectable ? "" : "disabled"} data-action="toggle" data-scope="${scope}" data-id="${enc(item.id)}" aria-label="Seleziona"></button>` : `<span style="width:20px"></span>`}
      <span class="file-ico ${tint}">${ICON(ic)}</span>
      <span class="row-main">
        <span class="row-name"><span class="name">${esc(item.name)}</span>${item.advice ? adviceBadges(item.advice) : riskPill(item)}</span>
        <span class="row-detail" title="${esc(item.path || "")}">${esc(rowDetail)}</span>
        ${item.advice ? adviceReason(item.advice) : ""}
      </span>
      <span class="row-size">${bytes(item.size)}</span>
      <button class="icon-btn row-action" data-action="reveal" data-path="${enc(item.path || "")}" title="Mostra nel Finder" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>
    </div>`;
  }

  function groupCard(scope, group, showAll = false) {
    const items = group.items || [];
    const total = group.total != null ? group.total : items.reduce((a, x) => a + (x.size || 0), 0);
    const expandKey = `${scope}:${group.id}`;
    const expanded = S.expanded.has(expandKey);
    const visible = expanded || showAll ? items : items.slice(0, 6);
    const selected = items.filter((x) => S.selected[scope].has(x.id)).length;
    const selectable = items.filter((x) => x.selectable !== false).length;
    const all = selectable > 0 && selected === selectable;
    return `<div class="card group">
      <div class="group-head">
        <span class="icon-tile sm tint-${group.accent || "violet"}">${ICON(group.symbol || "folder")}</span>
        <div style="min-width:0;flex:1">
          <div class="group-title">${esc(group.title)} ${items.some((x) => x.permanent) ? statusPill("Definitivo", "danger") : ""}</div>
          <div class="group-desc">${esc(group.explanation || "")}</div>
        </div>
        <span class="group-total">${bytes(total)}</span>
        <button class="btn ghost" data-action="group-select" data-scope="${scope}" data-group="${esc(group.id)}">${all ? "Deseleziona" : "Seleziona"}</button>
      </div>
      <div class="group-body">${visible.map((item) => itemRow(scope, item)).join("")}</div>
      ${items.length > 6 && !showAll ? `<button class="group-more" data-action="expand" data-group="${esc(expandKey)}">${expanded ? "Mostra meno" : `Mostra altri ${items.length - 6}`} ${ICON(expanded ? "chevron-down" : "chevron-right")}</button>` : ""}
    </div>`;
  }

  // ------------------------------------------------------------------
  // System Junk
  // ------------------------------------------------------------------

  function renderJunk() {
    const s = S.snap;
    const junk = s.junk;
    let body = "";
    if (!junk) {
      body = S.scanning && S.activeModule === "junk" ? progressCard("junk") : emptyState("trash", "Nessuna analisi ancora", "Avvia la scansione per vedere cache, log, cestino e dati sviluppatore.", `<button class="btn" data-action="scan" data-module="junk">${ICON("refresh")} Scansiona ora</button>`, "pink");
    } else {
      const selected = (junk.groups || []).flatMap((g) => g.items || []).filter((x) => S.selected.junk.has(x.id));
      const selectedSize = selected.reduce((a, x) => a + x.size, 0);
      body = `${progressCard("junk")}
      <div class="card summary">
        ${miniRing(junk.total ? selectedSize / junk.total : 0, bytes(junk.total), "totali")}
        <div class="summary-main">
          <div class="summary-title">${junk.groups.length} categorie · ${junk.itemCount} elementi</div>
          <div class="summary-sub">Selezionati ${selected.length} elementi · ${bytes(selectedSize)}</div>
          <div class="summary-pills">${statusPill(`Sicuri ${bytes(junk.safeSize)}`, "mint")} ${(junk.groups || []).some((g) => (g.items || []).some((x) => x.permanent)) ? statusPill("Cestino definitivo", "danger") : ""}</div>
        </div>
        <div class="summary-actions">
          <button class="btn secondary small" data-action="select-safe" data-scope="junk">Seleziona sicuri</button>
          <button class="btn ghost" data-action="select-all" data-scope="junk" data-value="false">Deseleziona tutto</button>
        </div>
      </div>
      <div class="stack">${(junk.groups || []).map((g) => groupCard("junk", g)).join("")}</div>
      ${(junk.groups || []).length === 0 ? emptyState("check", "Tutto pulito", "Non ho trovato file temporanei da rimuovere nelle aree consentite.", `<button class="btn secondary" data-action="scan" data-module="junk">Ripeti scansione</button>`, "mint") : ""}
      ${cleanupActionBar("junk")}`;
    }
    return `${pageHead("Pulizia", "System Junk", "Cache, log, cestino e dati sviluppatore: decidi tu cosa eliminare.", scanButton("junk"))}${permissionBanner()}${body}`;
  }

  // ------------------------------------------------------------------
  // File grandi
  // ------------------------------------------------------------------

  function largeRow(item) {
    const checked = S.selected.large.has(item.id);
    const [ic, tint] = fileVisual(item);
    const a = item.advice;
    return `<div class="row">
      <button class="check ${checked ? "on" : ""}" data-action="toggle" data-scope="large" data-id="${enc(item.id)}" aria-label="Seleziona"></button>
      <span class="file-ico ${tint}">${ICON(ic)}</span>
      <span class="row-main">
        <span class="row-name"><span class="name">${esc(item.name)}</span>${adviceBadges(a)}</span>
        <span class="row-detail">Ultima apertura: ${item.lastOpened ? dateShort(item.lastOpened) : "non disponibile"} · ${esc(item.detail || item.path || "")}</span>
        ${adviceReason(a)}
      </span>
      <span class="row-size">${bytes(item.size)}</span>
      <button class="icon-btn row-action" data-action="reveal" data-path="${enc(item.path || "")}" title="Mostra nel Finder" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>
    </div>`;
  }

  function largeVisible() {
    return (S.snap.large || []).filter((x) => S.large.verdict === "all" || x.advice?.verdict === S.large.verdict);
  }

  function renderLarge() {
    const s = S.snap;
    const items = s.large || [];
    const minMB = Math.round(Number(s.largeMinSize || 100_000_000) / 1_000_000);
    const ages = [[0, "Tutte"], [180, "6 mesi"], [365, "12 mesi"]];
    const options = `<div class="card filters large-options">
      <div class="filter-row"><span class="filter-label">Ultima apertura</span><div class="chips">
        ${ages.map(([days, label]) => chip(days === 0 ? "Tutte" : `Non aperti da ${label}`, Number(s.largeOlderThanDays || 0) === days, "large-age", `data-days="${days}"`)).join("")}
      </div></div>
      <div class="filter-row large-threshold-row"><label class="filter-label" for="large-threshold">Dimensione minima</label><input id="large-threshold" type="range" min="50" max="5000" step="50" value="${minMB}" data-input="large-threshold"><b id="large-threshold-value">${minMB >= 1000 ? `${num.format(minMB / 1000)} GB` : `${minMB} MB`}</b></div>
      <div class="summary-sub large-age-note">I filtri per età usano la data di ultimo accesso registrata da macOS. I file senza questa data non compaiono nei risultati per età.</div>
    </div>`;
    let body = options;
    if (!items.length) {
      body += S.scanning && S.activeModule === "largeFiles" ? progressCard("largeFiles") : emptyState("drive", "Nessun file trovato", `Non ci sono file sopra ${minMB >= 1000 ? `${num.format(minMB / 1000)} GB` : `${minMB} MB`} con questo filtro per età.`, `<button class="btn" data-action="scan" data-module="largeFiles">${ICON("refresh")} Scansiona ora</button>`, "amber");
    } else {
      const info = selectedInfo("large");
      const visible = largeVisible();
      const count = (v) => items.filter((x) => x.advice?.verdict === v).length;
      const sizeOf = (v) => items.filter((x) => x.advice?.verdict === v).reduce((a, x) => a + x.size, 0);
      body += `${progressCard("largeFiles")}
      <div class="card summary">
        ${miniRing(items.length ? info.count / items.length : 0, bytes(info.size), "selezionati")}
        <div class="summary-main">
          <div class="summary-title">${items.length} file · ${bytes(items.reduce((a, x) => a + x.size, 0))}</div>
          <div class="summary-sub"><b style="color:#1aa77a">${bytes(sizeOf("recommended"))}</b> consigliati da rimuovere · ${bytes(sizeOf("review"))} da valutare · ${bytes(sizeOf("avoid"))} meglio non toccare</div>
        </div>
        <div class="summary-actions"><button class="btn secondary small" data-action="large-select-recommended">Seleziona consigliati</button></div>
      </div>
      <div class="card filters">
        <div class="filter-row"><span class="filter-label">Consiglio</span><div class="chips">
          ${chip("Tutti", S.large.verdict === "all", "large-verdict", 'data-verdict="all"', items.length)}
          ${VERDICTS.map(([k, l]) => count(k) ? chip(l, S.large.verdict === k, "large-verdict", `data-verdict="${k}"`, count(k)) : "").join("")}
        </div></div>
      </div>
      <div class="card list-card">${visible.map(largeRow).join("") || `<div class="row"><span class="summary-sub">Nessun file in questa categoria.</span></div>`}</div>
      ${cleanupActionBar("large")}`;
    }
    return `${pageHead("Spazio", "File grandi", "Ogni file è classificato: di sistema o tuo, e se conviene rimuoverlo.", scanButton("largeFiles"))}${body}`;
  }

  // ------------------------------------------------------------------
  // Duplicati
  // ------------------------------------------------------------------

  const FILE_CATS = [
    ["images", "Immagini", "photo"], ["videos", "Video", "film"], ["audio", "Audio", "music"],
    ["documents", "Documenti", "doc"], ["archives", "Archivi", "archive"], ["other", "Altro", "database"]
  ];
  const catIcon = (cat) => (FILE_CATS.find((c) => c[0] === cat) || FILE_CATS[5])[2];
  const chip = (label, on, action, attrs = "", count = null) =>
    `<button class="chip ${on ? "on" : ""}" data-action="${action}" ${attrs}>${esc(label)}${count != null ? ` <span class="count">${count}</span>` : ""}</button>`;

  const FILE_SEARCH_SIZES = [
    ["any", "Qualsiasi dimensione"], ["under10MB", "Meno di 10 MB"], ["from10To100MB", "10–100 MB"],
    ["from100MBTo1GB", "100 MB–1 GB"], ["from1To10GB", "1–10 GB"], ["over10GB", "Oltre 10 GB"]
  ];

  function fileSearchRow(item) {
    const [icon, tint] = fileVisual(item);
    return `<div class="row">
      <span class="file-ico ${tint}">${ICON(icon)}</span>
      <span class="row-main">
        <span class="row-name"><span class="name">${esc(item.name)}</span></span>
        <span class="row-detail file-search-path" data-no-translate>${esc(item.path)}</span>
      </span>
      <span class="row-size">${bytes(item.size)}</span>
      <button class="icon-btn row-action" data-action="reveal" data-path="${enc(item.path)}" title="Mostra nel Finder" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>
    </div>`;
  }

  function renderFileSearch() {
    const s = S.snap;
    const items = s.fileSearchResults || [];
    const isRunning = S.scanning && S.activeModule === "fileSearch";
    const visible = items.slice(0, S.fileSearch.limit);
    const totalSize = items.reduce((sum, item) => sum + Number(item.size || 0), 0);
    const types = [
      ["any", "Tutti i tipi"], ["images", "Immagini"], ["videos", "Video"], ["audio", "Audio"],
      ["documents", "Documenti"], ["archives", "Archivi"], ["code", "Codice"], ["installers", "Installer e immagini disco"], ["other", "Altri tipi"]
    ];
    const resultPanel = isRunning
      ? progressCard("fileSearch")
      : !s.fileSearchHasSearched || S.fileSearch.dirty
        ? emptyState("search", "Cerca in una cartella", "Inserisci un nome o scegli un filtro. La ricerca parte dalla cartella Inizio, oppure scegli una cartella o un disco.", "", "violet")
        : items.length
          ? `<div class="card summary file-search-summary">
              <div class="summary-main">
                <div class="summary-title">${items.length}${s.fileSearchTruncated ? "+" : ""} file · ${bytes(totalSize)}</div>
                <div class="summary-sub">Controllati ${int.format(s.fileSearchScannedEntries || 0)} elementi${s.fileSearchAsAdmin ? " · ricerca come amministratore" : ""}${s.fileSearchUnreadableFolders ? ` · ${s.fileSearchUnreadableFolders} cartelle non leggibili` : ""}${s.fileSearchTruncated ? " · risultati limitati per mantenere la ricerca rapida" : ""}</div>
              </div>
            </div>
            <div class="card list-card">${visible.map(fileSearchRow).join("")}</div>
            ${items.length > S.fileSearch.limit ? `<div class="more-row"><button class="btn secondary small" data-action="file-search-more">Mostra altri ${Math.min(200, items.length - S.fileSearch.limit)}</button></div>` : ""}`
          : emptyState("search", "Nessun file trovato", s.fileSearchError ? "La ricerca non è stata completata. Consulta il messaggio sopra e riprova." : "Non ci sono file che corrispondono ai filtri scelti in questa cartella.", "", "violet");
    const searchError = s.fileSearchError ? `<div class="banner amber" style="margin-bottom:12px">${ICON("warning")}<div>${esc(s.fileSearchError)}${s.fileSearchAsAdmin ? ` <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri Accesso completo al disco</button>` : ""}</div></div>` : "";
    const unreadableNotice = s.fileSearchUnreadableFolders ? `<div class="banner amber" style="margin-bottom:12px">${ICON("lock")}<div>${s.fileSearchUnreadableFolders} cartelle non erano leggibili.${s.fileSearchAsAdmin ? ` <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri permessi macOS</button>` : " Seleziona “Cerca come amministratore” o concedi Accesso completo al disco per riprovare."}</div></div>` : "";

    return `${pageHead("Strumenti", "Ricerca file", "Trova file per nome, tipo, dimensione e contenuti nascosti.")}
      <div class="card pad file-search-controls">
        <div class="file-search-root">
          <span class="icon-tile tint-violet" style="width:38px;height:38px">${ICON("folder")}</span>
          <div class="row-main"><div class="filter-label">Cerca in</div><div class="file-search-path" data-no-translate>${esc(s.fileSearchRoot || s.homePath || "")}</div></div>
          <button class="btn secondary small" data-action="file-search-pick">Scegli cartella</button>
        </div>
        <div class="file-search-grid">
          <label class="file-search-field"><span class="filter-label">Nome del file</span><input class="filter-input" type="search" data-input="file-search-name" value="${esc(S.fileSearch.name)}" placeholder="es. preventivo, .env, vacanze"></label>
          <label class="file-search-field"><span class="filter-label">Corrispondenza nome</span><select class="filter-select" data-input="file-search-match" value="${S.fileSearch.nameMatch}">
            <option value="contains" ${S.fileSearch.nameMatch === "contains" ? "selected" : ""}>Contiene</option><option value="startsWith" ${S.fileSearch.nameMatch === "startsWith" ? "selected" : ""}>Inizia con</option><option value="endsWith" ${S.fileSearch.nameMatch === "endsWith" ? "selected" : ""}>Finisce con</option>
          </select></label>
          <label class="file-search-field"><span class="filter-label">Tipo di file</span><select class="filter-select" data-input="file-search-type">
            ${types.map(([value, label]) => `<option value="${value}" ${S.fileSearch.fileType === value ? "selected" : ""}>${label}</option>`).join("")}
          </select></label>
        </div>
        <div class="filter-row file-search-size-row"><span class="filter-label">Dimensione</span><div class="chips">
          ${FILE_SEARCH_SIZES.map(([value, label]) => chip(label, S.fileSearch.sizeTarget === value, "file-search-size", `data-value="${value}"`)).join("")}
        </div></div>
        <label class="file-search-hidden"><input type="checkbox" data-input="file-search-hidden" ${S.fileSearch.includeHidden ? "checked" : ""}><span>Includi file e cartelle nascosti</span><span class="summary-sub">(nomi che iniziano con un punto)</span></label>
        <label class="file-search-hidden"><input type="checkbox" data-input="file-search-admin" ${S.fileSearch.asAdmin ? "checked" : ""}><span>Cerca come amministratore</span><span class="summary-sub">macOS può chiedere la password</span></label>
        <div class="summary-sub" style="margin:8px 0 12px">La ricerca usa privilegi amministratore solo per leggere la cartella scelta. Non sostituisce Accesso completo al disco, che macOS richiede separatamente. <button class="btn ghost" data-action="open-fda">Apri permessi macOS</button></div>
        <div class="file-search-footer"><span class="summary-sub">Ricerca in sola lettura. I file non vengono modificati.</span><button class="btn" data-action="file-search-run" ${S.scanning ? "disabled" : ""}>${ICON("search")} ${isRunning ? "Ricerca in corso…" : "Cerca file"}</button></div>
      </div>
      <div class="file-search-dirty" id="file-search-dirty-note" ${S.fileSearch.dirty && s.fileSearchHasSearched ? "" : "hidden"}>I filtri sono cambiati. Cerca di nuovo per aggiornare i risultati.</div>
      ${searchError}${unreadableNotice}${resultPanel}`;
  }

  function duplicateVisible() {
    const groups = S.snap.duplicates || [];
    return groups.filter((g) =>
      (S.dup.cat === "all" || g.category === S.dup.cat) &&
      (S.dup.vol === "all" || (g.files || []).some((f) => f.volume === S.dup.vol)) &&
      (S.dup.verdict === "all" || (g.files || []).some((f) => f.path !== g.keep && f.advice?.verdict === S.dup.verdict)));
  }

  function renderDuplicateOptions() {
    const s = S.snap;
    const vols = (s.volumes || []);
    const chosen = s.duplicateVolumes; // null = tutti
    const isOn = (mp) => !chosen || chosen.includes(mp);
    const sizes = [[100000, "100 KB"], [1000000, "1 MB"], [10000000, "10 MB"], [100000000, "100 MB"]];
    return `<div class="card filters">
      <div class="filter-row"><span class="filter-label">Dischi</span><div class="chips">
        ${chip("Tutti i dischi", !chosen, "dup-vol-all")}
        ${vols.map((v) => chip(v.name, !!chosen && isOn(v.mountPoint), "dup-vol-toggle", `data-mount="${esc(v.mountPoint)}"`)).join("")}
      </div></div>
      <div class="filter-row"><span class="filter-label">File da</span><div class="chips">
        ${sizes.map(([v, l]) => chip(`≥ ${l}`, Number(s.duplicateMinSize || 1000000) === v, "dup-min", `data-size="${v}"`)).join("")}
      </div><span class="summary-sub" style="margin-left:6px">Scansione diretta anche dei file non indicizzati. Esclusi l'interno di app, librerie Foto/Musica e ~/Library.</span></div>
    </div>`;
  }

  function renderDuplicates() {
    const s = S.snap;
    const groups = s.duplicates || [];
    let body = renderDuplicateOptions();
    if (!groups.length) {
      body += S.scanning && S.activeModule === "duplicates" ? progressCard("duplicates") : emptyState("copy", "Nessun duplicato", "Avvia la scansione: confronto il contenuto (SHA-256) di tutti i tipi di file, su tutti i dischi selezionati.", `<button class="btn" data-action="scan" data-module="duplicates">${ICON("refresh")} Scansiona ora</button>`, "cyan");
    } else {
      const visible = duplicateVisible();
      const info = selectedInfo("duplicates");
      const wasted = groups.reduce((a, g) => a + (g.wasted || 0), 0);
      const catCount = (cat) => groups.filter((g) => g.category === cat).length;
      const volNames = [...new Set(groups.flatMap((g) => (g.files || []).map((f) => f.volume)))];
      body += `${progressCard("duplicates")}
      <div class="card summary">
        ${miniRing(wasted ? info.size / wasted : 0, bytes(wasted), "recuperabili")}
        <div class="summary-main">
          <div class="summary-title">${groups.length} gruppi · ${bytes(wasted)} duplicati</div>
          <div class="summary-sub">In ogni gruppo conservo la copia più importante (sistema, app o cartelle personali; a parità la più vecchia). Ogni duplicato viene confermato confrontando il contenuto completo.</div>
        </div>
        <div class="summary-actions"><button class="btn secondary small" data-action="dup-select-visible">Seleziona copie consigliate</button></div>
      </div>
      <div class="card filters">
        <div class="filter-row"><span class="filter-label">Tipo</span><div class="chips">
          ${chip("Tutti", S.dup.cat === "all", "dup-cat", 'data-cat="all"', groups.length)}
          ${FILE_CATS.map(([k, l]) => catCount(k) ? chip(l, S.dup.cat === k, "dup-cat", `data-cat="${k}"`, catCount(k)) : "").join("")}
        </div></div>
        <div class="filter-row"><span class="filter-label">Consiglio</span><div class="chips">
          ${chip("Tutti", S.dup.verdict === "all", "dup-verdict", 'data-verdict="all"', groups.length)}
          ${VERDICTS.map(([k, l]) => { const n = groups.filter((g) => (g.files || []).some((f) => f.path !== g.keep && f.advice?.verdict === k)).length; return n ? chip(l, S.dup.verdict === k, "dup-verdict", `data-verdict="${k}"`, n) : ""; }).join("")}
        </div></div>
        ${volNames.length > 1 ? `<div class="filter-row"><span class="filter-label">Disco</span><div class="chips">
          ${chip("Tutti", S.dup.vol === "all", "dup-vol", 'data-vol="all"')}
          ${volNames.map((v) => chip(v, S.dup.vol === v, "dup-vol", `data-vol="${esc(v)}"`)).join("")}
        </div></div>` : ""}
      </div>
      <div class="banner amber">${ICON("info")}<div>La selezione riguarda sempre i singoli file: non elimina le cartelle che li contengono. Puoi selezionare una copia consigliata o scegliere manualmente un altro file duplicato, uno alla volta.</div></div>
      <div class="stack">${visible.slice(0, S.dup.limit).map((g) => {
        const recommendedCopies = (g.files || []).filter((f) => f.path !== g.keep && f.advice?.verdict === "recommended");
        const selectedRecommended = recommendedCopies.filter((f) => S.selected.duplicates.has(f.path)).length;
        const rows = (g.files || []).map((f) => {
          const isOriginal = f.path === g.keep;
          return `<div class="row">
            ${isOriginal ? `<span style="width:20px"></span>` : `<button class="check ${S.selected.duplicates.has(f.path) ? "on" : ""}" data-action="toggle" data-scope="duplicates" data-id="${enc(f.path)}" aria-label="Seleziona il singolo file duplicato ${esc(f.name)}" title="Seleziona solo questo file: la cartella non verrà eliminata"></button>`}
            <span class="file-ico ${isOriginal ? "mint" : "cyan"}">${ICON(isOriginal ? "shield-check" : catIcon(g.category))}</span>
            <span class="row-main">
              <span class="row-name"><span class="name">${esc(f.name)}</span>${isOriginal ? statusPill("Da conservare", "mint") + (f.advice ? statusPill(f.advice.isSystem ? `${f.advice.owner} · sistema` : f.advice.owner, f.advice.isSystem ? "gray" : "blue") : "") : adviceBadges(f.advice)}</span>
              <span class="row-detail">${esc(f.volume)} · ${esc(f.path.replace(/^.*?\/Users\/[^/]+/, "~"))}</span>
              ${isOriginal ? "" : adviceReason(f.advice)}
            </span>
            <span class="row-size">${bytes(g.size)}</span>
            <button class="icon-btn row-action" data-action="reveal" data-path="${enc(f.path)}" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>
          </div>`;
        }).join("");
        return `<div class="card group">
          <div class="group-head">
            <span class="icon-tile sm tint-cyan">${ICON(catIcon(g.category))}</span>
            <div style="min-width:0;flex:1"><div class="group-title">${g.files.length} copie identiche</div><div class="group-desc">${bytes(g.size)} ciascuna · hash ${esc(String(g.hash || "").slice(0, 10))}…</div></div>
            ${statusPill(`${bytes(g.wasted)} recuperabili`, "cyan")}
            ${["images", "videos"].includes(g.category) ? `<button class="btn secondary small" data-action="dup-preview" data-group="${esc(g.id)}">${ICON(g.category === "videos" ? "film" : "photo")} Confronta</button>` : ""}
            ${recommendedCopies.length ? `<button class="btn ghost" data-action="group-select" data-scope="duplicates" data-group="${esc(g.id)}">${selectedRecommended ? "Deseleziona consigliate" : "Seleziona consigliate"}</button>` : ""}
          </div>
          <div class="group-body">${rows}</div>
        </div>`;
      }).join("")}</div>
      ${visible.length > S.dup.limit ? `<div class="more-row"><button class="btn secondary small" data-action="dup-more">Mostra altri ${Math.min(80, visible.length - S.dup.limit)} di ${visible.length - S.dup.limit}</button></div>` : ""}
      ${actionBar("duplicates", "Sposta nel Cestino")}`;
    }
    return `${pageHead("Spazio", "Duplicati", "Copie identiche di qualsiasi tipo di file, su tutti i dischi collegati.", scanButton("duplicates"))}${body}`;
  }


  // ------------------------------------------------------------------
  // Centro errori
  // ------------------------------------------------------------------

  function renderErrorCenter() {
    const issues = S.snap?.diagnostics || [];
    const count = issues.length;
    const body = count
      ? `<div class="card pad error-center-summary">
          <div class="error-center-summary-icon">${ICON("warning")}</div>
          <div class="error-center-summary-copy"><div class="section-title">${count} ${count === 1 ? "segnalazione" : "segnalazioni"}</div><div class="section-sub">Permessi da controllare, cartelle non accessibili e operazioni non completate.</div></div>
          <button class="btn secondary small" data-action="open-log">${ICON("doc")} Apri il log</button>
        </div>
        <div class="diagnostic-list">${issues.map((issue) => `<article class="card diagnostic-row">
          <span class="diagnostic-icon ${issue.category === "Permessi" ? "amber" : "danger"}">${ICON(issue.category === "Permessi" ? "lock" : "warning")}</span>
          <div class="diagnostic-copy">
            <div class="diagnostic-meta"><span class="pill ${issue.category === "Permessi" ? "amber" : "danger"}">${esc(issue.category)}</span><span>${dateFull(issue.date)}</span></div>
            <h3>${esc(issue.title)}</h3>
            <p>${esc(issue.detail)}</p>
            ${issue.path ? `<code>${esc(issue.path)}</code>` : ""}
          </div>
          ${issue.action === "open-fda" ? `<button class="btn secondary small diagnostic-action" data-action="open-fda">Apri Impostazioni</button>` : ""}
        </article>`).join("")}</div>`
      : `<div class="card empty error-center-empty">
          <div class="empty-orb tint-mint">${ICON("check")}</div><h3>Nessun problema rilevato</h3>
          <p>Qui compariranno permessi mancanti, cartelle non leggibili e operazioni che non sono riuscite.</p>
          <button class="btn secondary" data-action="open-log">${ICON("doc")} Apri il log</button>
        </div>`;
    return `${pageHead("Sistema", "Centro errori", "Permessi mancanti, cartelle non leggibili e operazioni fallite.", `<button class="btn secondary small" data-action="open-log">${ICON("doc")} Apri il log</button>`)}${body}`;
  }

  function renderDuplicatePreviewModal() {
    const state = S.duplicatePreview;
    if (!state) return "";
    const group = (S.snap?.duplicates || []).find((g) => g.id === state.groupID);
    const previews = state.previews || [];
    const cards = previews.map((file) => `<article class="dup-preview-card">
      <div class="dup-preview-image">${typeof file.dataURL === "string" ? `<img src="${file.dataURL}" alt="Anteprima ${esc(file.name)}">` : `<div class="dup-preview-missing">${ICON("photo")}<span>Anteprima non disponibile</span></div>`}</div>
      <div class="dup-preview-name">${esc(file.name)}</div>
      <code>${esc(file.path.replace(/^.*?\/Users\/[^/]+/, "~"))}</code>
      ${file.path === group?.keep ? statusPill("Da conservare", "mint") : ""}
    </article>`).join("");
    return `<div class="dup-preview-head"><div><div class="eyebrow">Duplicati</div><h3>Confronto visivo</h3><p>${group ? `${group.files.length} copie identiche · ${bytes(group.size)} ciascuna` : "Anteprima delle copie"}</p></div><button class="icon-btn" data-action="dup-preview-close" aria-label="Chiudi">${ICON("x")}</button></div>
      ${state.loading ? `<div class="dup-preview-loading"><span class="spinner"></span><span>Creo le anteprime…</span></div>` : `<div class="dup-preview-grid">${cards}</div>${state.total > previews.length ? `<p class="summary-sub dup-preview-note">Mostro le prime ${previews.length} copie di ${state.total}.</p>` : ""}`}
      <div class="modal-actions"><button class="btn secondary" data-action="dup-preview-close">Chiudi</button></div>`;
  }

  // ------------------------------------------------------------------
  // Space Lens
  // ------------------------------------------------------------------

  const LENS_COLORS = ["#7c5cfc", "#ff5fa2", "#38c6f4", "#35d6a4", "#ffb84d", "#5b8cff", "#ff8a4d", "#c45cf6", "#2fc3b4", "#f2667a"];

  function sunburstSVG(lens) {
    const items = (lens.items || []).filter((x) => x.size > 0);
    const total = Math.max(1, Number(lens.size));
    const cx = 170, cy = 170, r0 = 62, r1 = 160;
    let angle = -Math.PI / 2;
    const arcs = [];
    const polar = (r, a) => [cx + r * Math.cos(a), cy + r * Math.sin(a)];
    items.forEach((it, i) => {
      const sweep = (Number(it.size) / total) * Math.PI * 2;
      if (sweep < 0.004) { angle += sweep; return; }
      const a0 = angle, a1 = angle + Math.min(sweep, Math.PI * 2 - 0.0001);
      const large = a1 - a0 > Math.PI ? 1 : 0;
      const [x0, y0] = polar(r1, a0), [x1, y1] = polar(r1, a1), [x2, y2] = polar(r0, a1), [x3, y3] = polar(r0, a0);
      const color = it.isRest ? "#c9c6d6" : LENS_COLORS[i % LENS_COLORS.length];
      const action = it.isDir ? `data-action="lens-open" data-path="${enc(it.path)}"` : "";
      arcs.push(`<path class="lens-arc ${it.isDir ? "dir" : ""}" ${action} d="M${x0},${y0} A${r1},${r1} 0 ${large} 1 ${x1},${y1} L${x2},${y2} A${r0},${r0} 0 ${large} 0 ${x3},${y3} Z" fill="${color}"><title>${esc(it.name)} · ${bytes(it.size)}</title></path>`);
      angle += sweep;
    });
    return `<svg class="lens-svg" viewBox="0 0 340 340">
      <defs><radialGradient id="lensCore"><stop offset="0%" stop-color="#fff"/><stop offset="100%" stop-color="#f1edff"/></radialGradient></defs>
      ${arcs.join("")}
      <circle cx="${cx}" cy="${cy}" r="${r0 - 6}" fill="url(#lensCore)" ${lens.crumbs.length > 1 ? `class="lens-up" data-action="lens-open" data-path="${enc(lens.crumbs[lens.crumbs.length - 2].path)}"` : ""}></circle>
      <text x="${cx}" y="${cy - 4}" text-anchor="middle" class="lens-total">${esc(bytes(lens.size))}</text>
      <text x="${cx}" y="${cy + 16}" text-anchor="middle" class="lens-sub">${lens.crumbs.length > 1 ? "↑ indietro" : "totale"}</text>
    </svg>`;
  }

  function renderSpaceLens() {
    const s = S.snap;
    const lens = s.spaceLens;
    const vols = s.volumes || [];
    const home = s.homePath || "";
    const roots = chip("Cartella Inizio", s.spaceLensRoot === home, "lens-root", `data-path="${enc(home)}"`)
      + vols.map((v) => chip(v.name, s.spaceLensRoot === v.mountPoint, "lens-root", `data-path="${enc(v.mountPoint)}"`)).join("")
      + chip("Altra cartella…", false, "lens-pick");
    let body = `<div class="card filters"><div class="filter-row"><span class="filter-label">Analizza</span><div class="chips">${roots}</div></div></div>`;
    if (!lens) {
      body += S.scanning && S.activeModule === "spaceLens" ? progressCard("spaceLens")
        : emptyState("disk", "Guarda dove finisce lo spazio", "Space Lens misura ogni cartella e mostra una mappa interattiva: clicca un settore per entrarci, togli quello che non serve.", `<button class="btn" data-action="scan" data-module="spaceLens">${ICON("play")} Analizza ora</button>`, "cyan");
      return `${pageHead("Pulizia", "Space Lens", "Mappa interattiva delle cartelle più pesanti.", scanButton("spaceLens"))}${body}`;
    }
    const info = selectedInfo("spacelens");
    const items = lens.items || [];
    body += `${progressCard("spaceLens")}
      <div class="crumbs">${lens.crumbs.map((c, i) => i === lens.crumbs.length - 1 ? `<b>${esc(c.name)}</b>` : `<button class="crumb" data-action="lens-open" data-path="${enc(c.path)}">${esc(c.name)}</button><span class="crumb-sep">›</span>`).join("")}</div>
      <div class="lens-layout">
        <div class="card lens-chart">${sunburstSVG(lens)}
          <div class="summary-sub" style="text-align:center">${Number(lens.files).toLocaleString(UI_LOCALE)} file analizzati${lens.unreadable ? ` · ${lens.unreadable} cartelle non leggibili` : ""}<br>Ultima analisi: ${esc(dateFull(lens.scannedAt))}</div>
        </div>
        <div class="card group lens-list"><div class="group-body">${items.map((it, i) => {
          const pct = Number(lens.size) ? Math.round((Number(it.size) / Number(lens.size)) * 1000) / 10 : 0;
          const color = it.isRest ? "#c9c6d6" : LENS_COLORS[i % LENS_COLORS.length];
          const selectable = !it.isRest && it.advice && it.advice.verdict !== "avoid";
          return `<div class="row ${it.isDir ? "clickable" : ""}">
            ${selectable ? `<button class="check ${S.selected.spacelens.has(it.path) ? "on" : ""}" data-action="toggle" data-scope="spacelens" data-id="${enc(it.path)}"></button>` : `<span style="width:20px"></span>`}
            <span class="lens-dot" style="background:${color}"></span>
            <span class="row-main" ${it.isDir ? `data-action="lens-open" data-path="${enc(it.path)}"` : ""}>
              <span class="row-name"><span class="name">${esc(it.name)}${it.isDir ? " ›" : ""}</span>${it.advice ? adviceBadges(it.advice) : ""}</span>
              <span class="row-detail">${pct}% · ${it.isDir ? `${Number(it.count).toLocaleString(UI_LOCALE)} file` : it.isPackage ? "pacchetto" : it.isRest ? `${Number(it.count).toLocaleString(UI_LOCALE)} file piccoli` : "file"}</span>
              ${it.advice && it.advice.verdict !== "review" ? adviceReason(it.advice) : ""}
            </span>
            <span class="row-size">${bytes(it.size)}</span>
            ${it.isRest ? "" : `<button class="icon-btn row-action" data-action="reveal" data-path="${enc(it.path)}" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>`}
          </div>`;
        }).join("")}</div></div>
      </div>
      ${actionBar("spacelens", "Sposta nel Cestino")}`;
    return `${pageHead("Pulizia", "Space Lens", "Mappa interattiva delle cartelle più pesanti.", scanButton("spaceLens"))}${body}`;
  }

  // ------------------------------------------------------------------
  // Prestazioni
  // ------------------------------------------------------------------

  function renderPerformance() {
    const s = S.snap;
    const perf = s.performance || {};
    const items = perf.items || [];
    const mem = perf.memory;
    if (!items.length && !mem) {
      const body = S.scanning && S.activeModule === "performance" ? progressCard("performance")
        : emptyState("bolt", "Fai andare il Mac più veloce", "Controllo cosa parte da solo all'avvio, quali app usano più memoria e ti propongo operazioni di manutenzione.", `<button class="btn" data-action="scan" data-module="performance">${ICON("play")} Analizza ora</button>`, "amber");
      return `${pageHead("Velocità", "Prestazioni", "Elementi di avvio, memoria e manutenzione.", scanButton("performance"))}${body}`;
    }
    const usedPct = mem ? Math.round((Number(mem.used) / Number(mem.total)) * 100) : 0;
    const pressureTone = mem?.pressure === "Normale" ? "mint" : mem?.pressure === "Attenzione" ? "amber" : "danger";
    const f = S.perf.verdict;
    const visible = items.filter((x) => f === "all" || x.advice.verdict === f);
    const count = (v) => items.filter((x) => x.advice.verdict === v).length;
    const maxMem = Math.max(1, ...(perf.processes || []).map((p) => Number(p.memory)));
    let body = `<div class="grid-2" style="margin-bottom:14px">
      <div class="card pad">
        <div style="display:flex;align-items:center;gap:16px">
          ${miniRing(usedPct / 100, `${usedPct}%`, "memoria")}
          <div style="flex:1">
            <div class="summary-title">${bytes(mem?.used || 0)} usati di ${bytes(mem?.total || 0)}</div>
            <div class="summary-sub">Pressione ${statusPill(mem?.pressure || "—", pressureTone)} · compressa ${bytes(mem?.compressed || 0)} · swap ${bytes(mem?.swap || 0)}</div>
            <div class="summary-sub" style="margin-top:6px">${mem?.pressure === "Normale" ? "La memoria è sufficiente: non serve \"liberare RAM\"." : "Chiudi le app che usano più memoria qui accanto."}</div>
          </div>
          <button class="btn secondary small" data-action="perf-refresh">${ICON("refresh")}</button>
        </div>
      </div>
      <div class="card pad">
        <div class="section-title" style="margin-bottom:8px">App che usano più memoria</div>
        ${(perf.processes || []).slice(0, 7).map((p) => `<div class="proc-row">
          <span class="proc-name">${esc(p.name)}</span>
          <span class="proc-bar"><span style="width:${Math.max(3, Math.round((Number(p.memory) / maxMem) * 100))}%"></span></span>
          <span class="proc-val">${bytes(p.memory)}</span>
          ${p.isApp ? `<button class="btn ghost" style="height:24px;padding:0 9px" data-action="perf-quit" data-pid="${p.pid}">Chiudi</button>` : `<span style="width:52px"></span>`}
        </div>`).join("")}
      </div>
    </div>
    <div class="section-head"><div><div class="section-title">Elementi di avvio</div><div class="section-sub">Programmi che partono da soli all'accesso o in background. Disattivarli non li cancella.</div></div>
      <button class="btn ghost" data-action="open-login-items">Elementi login di macOS ${ICON("external")}</button></div>
    <div class="card filters"><div class="filter-row"><span class="filter-label">Consiglio</span><div class="chips">
      ${chip("Tutti", f === "all", "perf-verdict", 'data-verdict="all"', items.length)}
      ${VERDICTS.map(([k, l]) => count(k) ? chip(l, f === k, "perf-verdict", `data-verdict="${k}"`, count(k)) : "").join("")}
    </div></div></div>
    <div class="card group" style="margin-bottom:14px"><div class="group-body">${visible.map((x) => `<div class="row">
      <span class="file-ico ${x.programExists ? "amber" : "danger"}">${ICON(x.programExists ? "bolt" : "warning")}</span>
      <span class="row-main">
        <span class="row-name"><span class="name">${esc(x.label)}</span>${adviceBadges(x.advice)}${x.disabled ? statusPill("Disattivato", "gray") : x.loaded ? statusPill("Attivo", "mint") : ""}</span>
        <span class="row-detail">${esc(x.scope)} · ${esc(x.program ? x.program.replace(/^.*?\/Users\/[^/]+/, "~") : "nessun programma")}</span>
        ${adviceReason(x.advice)}
      </span>
      <div style="display:flex;gap:6px;align-items:center">
        ${x.advice.verdict === "avoid" ? "" : `<button class="btn secondary small" data-action="perf-toggle" data-id="${x.id}" data-enabled="${x.disabled}">${x.disabled ? "Riattiva" : "Disattiva"}${x.isUser ? "" : " " + ICON("lock")}</button>`}
        ${x.isUser && x.advice.verdict === "recommended" ? `<button class="btn small" data-action="perf-trash" data-id="${x.id}">${ICON("trash")} Rimuovi</button>` : ""}
        <button class="icon-btn" data-action="reveal" data-path="${enc(x.plist)}" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>
      </div>
    </div>`).join("") || `<div class="row"><span class="summary-sub">Nessun elemento.</span></div>`}</div></div>
    <div class="section-head"><div><div class="section-title">Manutenzione</div><div class="section-sub">Operazioni sicure di macOS. Quelle con il lucchetto chiedono la password di amministratore.</div></div></div>
    <div class="grid-3">${(perf.tasks || []).map((t) => `<div class="card pad task-card">
      <div class="row-name"><b>${esc(t.title)}</b>${t.admin ? ICON("lock", "pill-ico") : ""}</div>
      <div class="summary-sub" style="margin:6px 0 12px">${esc(t.detail)}</div>
      <button class="btn secondary small" data-action="perf-task" data-id="${t.id}" ${perf.runningTask ? "disabled" : ""}>${perf.runningTask === t.id ? "In corso…" : "Esegui"}</button>
    </div>`).join("")}</div>`;
    return `${pageHead("Velocità", "Prestazioni", "Elementi di avvio, memoria e manutenzione.", `${scanButton("performance")} <button class="btn secondary small" data-action="nav" data-route="processMonitor">${ICON("cpu")} Monitor processi</button>`)}${body}`;
  }

  function processMonitorSortValue(process, key) {
    if (key === "name" || key === "user" || key === "state") return String(process[key] || "").toLocaleLowerCase(UI_LOCALE);
    if (key === "elapsed") {
      const match = String(process.elapsed || "").match(/^(?:(\d+)-)?(?:(\d+):)?(\d+):(\d+)$/);
      if (!match) return 0;
      return Number(match[1] || 0) * 86400 + Number(match[2] || 0) * 3600 + Number(match[3]) * 60 + Number(match[4]);
    }
    if (key === "gpu") {
      const value = process.gpuTimeMsPerSecond;
      return value == null || !Number.isFinite(Number(value)) ? null : Number(value);
    }
    const numericKey = { pid: "pid", parentPID: "parentPID", cpu: "cpu", residentMemory: "residentMemory", virtualMemory: "virtualMemory" }[key];
    return numericKey ? Number(process[numericKey]) || 0 : null;
  }

  function processMonitorSortHeader(key, label) {
    const active = S.processMonitor.sort === key;
    const direction = active ? S.processMonitor.sortDirection : "none";
    const arrow = active ? (direction === "asc" ? "↑" : "↓") : "↕";
    return `<th scope="col" aria-sort="${direction === "none" ? "none" : direction === "asc" ? "ascending" : "descending"}"><button class="process-monitor-sort ${active ? "active" : ""}" data-action="process-monitor-sort" data-sort-key="${key}" aria-label="${label}" title="${label}"><span>${label}</span><span class="process-monitor-sort-arrow" aria-hidden="true">${arrow}</span></button></th>`;
  }

  function processMonitorResultsHTML() {
    const all = S.processMonitor.rows || [];
    const query = S.processMonitor.query.trim().toLocaleLowerCase(UI_LOCALE);
    const rows = all.filter((process) => {
      if (S.processMonitor.scope === "mine" && Number(process.uid) !== Number(S.snap?.currentUID)) return false;
      if (!query) return true;
      return [process.name, process.path, process.user, process.bundleID, String(process.pid)]
        .some((value) => String(value || "").toLocaleLowerCase(UI_LOCALE).includes(query));
    });
    rows.sort((a, b) => {
      const left = processMonitorSortValue(a, S.processMonitor.sort);
      const right = processMonitorSortValue(b, S.processMonitor.sort);
      if (left == null) return right == null ? String(a.name).localeCompare(String(b.name), UI_LOCALE) : 1;
      if (right == null) return -1;
      const comparison = typeof left === "string" ? left.localeCompare(right, UI_LOCALE) : left - right;
      return comparison * (S.processMonitor.sortDirection === "asc" ? 1 : -1);
    });
    const visible = rows.slice(0, S.processMonitor.limit);
    const cpuTotal = all.reduce((sum, process) => sum + Number(process.cpu || 0), 0);
    const memoryTotal = all.reduce((sum, process) => sum + Number(process.residentMemory || 0), 0);
    const updated = S.processMonitor.updatedAt
      ? new Date(S.processMonitor.updatedAt).toLocaleTimeString(UI_LOCALE, { hour: "2-digit", minute: "2-digit", second: "2-digit" })
      : "—";
    const gpuAvailable = rows.some((process) => processMonitorSortValue(process, "gpu") != null);
    const gpuHeader = gpuAvailable
      ? processMonitorSortHeader("gpu", "GPU")
      : `<th aria-sort="none"><span class="process-monitor-sort-disabled" title="Dati GPU non disponibili: macOS richiede privilegi amministratore per il campionamento per processo.">GPU <span aria-hidden="true">†</span></span></th>`;
    const rowsHTML = visible.map((process) => `<tr>
      <td class="process-monitor-table-identity">
        <div class="process-monitor-identity">
          <span class="icon-tile ${process.isApp ? "tint-violet" : "tint-cyan"}" style="width:34px;height:34px">${ICON(process.isApp ? "app" : "cpu")}</span>
          <div class="process-monitor-name-block">
            <div class="row-name"><span class="name" title="${esc(process.name)}">${esc(process.name)}</span>${statusPill(process.isApp ? "App" : "Processo", process.isApp ? "violet" : "gray")}</div>
            <div class="process-monitor-path code" title="${esc(process.path)}">${esc(process.path)}</div>
          </div>
        </div>
      </td>
      <td class="process-monitor-number">${process.pid}</td>
      <td class="process-monitor-number">${process.parentPID}</td>
      <td class="process-monitor-number">${num.format(Number(process.cpu) || 0)}%</td>
      <td class="process-monitor-number" title="${num.format(Number(process.memoryPercent) || 0)}%">${bytes(process.residentMemory)} <small>${num.format(Number(process.memoryPercent) || 0)}%</small></td>
      <td class="process-monitor-number">${bytes(process.virtualMemory)}</td>
      <td class="process-monitor-number ${gpuAvailable ? "" : "process-monitor-unavailable"}" title="${gpuAvailable ? "" : "Dato GPU non disponibile senza campionamento privilegiato"}">${process.gpuTimeMsPerSecond == null ? "N/D" : `${num.format(Number(process.gpuTimeMsPerSecond))} ms/s`}</td>
      <td>${esc(process.user)}</td>
      <td class="process-monitor-state" title="${esc(process.state || "—")}">${esc(process.state || "—")}</td>
      <td class="process-monitor-number">${esc(process.elapsed || "—")}</td>
      <td class="process-monitor-action"><button class="btn ${process.canTerminate ? "danger" : "ghost"} small process-monitor-terminate" data-action="process-monitor-terminate" data-pid="${process.pid}" data-path="${enc(process.path)}" ${process.canTerminate ? "" : `disabled title="${esc(process.protectionReason || "Processo protetto")}"`}>${process.canTerminate ? "Termina" : "Protetto"}</button></td>
    </tr>`).join("");

    const emptyTitle = S.processMonitor.loaded
      ? (query || S.processMonitor.scope === "mine" ? "Nessun processo corrisponde ai filtri." : "Nessun processo trovato.")
      : "Lettura dei processi in corso…";
    const tableHTML = visible.length ? `<div class="process-monitor-table-wrap"><table class="process-monitor-table"><thead><tr>
      ${processMonitorSortHeader("name", "Processo")}${processMonitorSortHeader("pid", "PID")}${processMonitorSortHeader("parentPID", "PPID")}${processMonitorSortHeader("cpu", "CPU")}${processMonitorSortHeader("residentMemory", "Memoria")}${processMonitorSortHeader("virtualMemory", "Virtuale")}${gpuHeader}${processMonitorSortHeader("user", "Utente")}${processMonitorSortHeader("state", "Stato")}${processMonitorSortHeader("elapsed", "Tempo")}
      <th><span class="process-monitor-sort-disabled">Azione</span></th>
    </tr></thead><tbody>${rowsHTML}</tbody></table></div>` : `<div class="process-monitor-empty">${ICON("cpu")}<span>${emptyTitle}</span></div>`;
    return `<div class="grid-3 process-monitor-summary">
      <div class="card pad"><div class="metric-label">Processi rilevati</div><div class="process-monitor-total">${int.format(all.length)}</div><div class="summary-sub">Aggiornato ${updated}</div></div>
      <div class="card pad"><div class="metric-label">CPU complessiva</div><div class="process-monitor-total">${num.format(cpuTotal)}%</div><div class="summary-sub">La somma può superare 100% su più core</div></div>
      <div class="card pad"><div class="metric-label">Memoria residente (RSS)</div><div class="process-monitor-total">${bytes(memoryTotal)}</div><div class="summary-sub">Stima aggregata dei processi elencati</div></div>
    </div>
    <div class="section-head process-monitor-list-head"><div><div class="section-title">Elenco processi <span class="pill cyan">${int.format(rows.length)}</span></div><div class="section-sub">Clicca un’intestazione per ordinare; scorri orizzontalmente per le altre colonne. Aggiornamento automatico ogni 5 secondi.</div></div></div>
    ${gpuAvailable ? "" : `<div class="process-monitor-gpu-note">${ICON("info")} <span>I dati GPU per singolo processo richiedono il campionamento privilegiato di macOS; al momento la colonna mostra N/D.</span></div>`}
    <div class="card process-monitor-list">${tableHTML}${rows.length > visible.length ? `<div class="more-row"><button class="btn secondary small" data-action="process-monitor-more">Mostra altri ${Math.min(100, rows.length - visible.length)}</button></div>` : ""}</div>`;
  }

  function updateProcessMonitorView() {
    const results = $("#process-monitor-results");
    if (!results || S.route !== "processMonitor") return;
    const previousScrollLeft = results.querySelector(".process-monitor-table-wrap")?.scrollLeft || 0;
    results.innerHTML = processMonitorResultsHTML();
    const table = results.querySelector(".process-monitor-table-wrap");
    if (table) table.scrollLeft = previousScrollLeft;
    window.CleanMyDeviceI18N?.apply(results, UI_LOCALE);
  }

  function renderProcessMonitor() {
    return `${pageHead("Velocità", "Monitor processi", "Controlla risorse, proprietario e stato di ogni processo in esecuzione.", `<button class="btn secondary small" data-action="process-monitor-refresh">${ICON("refresh")} Aggiorna ora</button>`)}
      <div class="card pad process-monitor-controls">
        <label class="process-monitor-search"><span class="filter-label">Cerca processo</span><input class="filter-input" data-input="process-monitor-search" value="${esc(S.processMonitor.query)}" placeholder="Nome, PID, utente o percorso"></label>
        <label><span class="filter-label">Elenco</span><select class="filter-select" data-input="process-monitor-scope"><option value="all" ${S.processMonitor.scope === "all" ? "selected" : ""}>Tutti i processi</option><option value="mine" ${S.processMonitor.scope === "mine" ? "selected" : ""}>Solo il mio utente</option></select></label>
      </div>
      <div class="process-monitor-notice">${ICON("info")} Puoi terminare i processi del tuo utente. App e processi protetti da macOS non si possono terminare qui. La chiusura può far perdere dati non salvati.</div>
      <div id="process-monitor-results">${processMonitorResultsHTML()}</div>`;
  }

  // ------------------------------------------------------------------
  // Applicazioni
  // ------------------------------------------------------------------

  function appColor(name) {
    const palette = [
      ["#7c5cfc", "#a78bff"], ["#ff5fa2", "#ff9bc4"], ["#38c6f4", "#7be3ff"],
      ["#35d6a4", "#7bebc9"], ["#ffb84d", "#ffd38a"], ["#5b8cff", "#9bb8ff"],
      ["#ff8a4d", "#ffb38a"], ["#9b7bff", "#c3b2ff"]
    ];
    let hash = 0;
    for (let i = 0; i < name.length; i++) hash = (hash * 31 + name.charCodeAt(i)) >>> 0;
    return palette[hash % palette.length];
  }

  function filteredApps() {
    const apps = (S.snap?.apps || []).filter((a) => {
      const q = S.appSearch.trim().toLowerCase();
      return !q || a.name.toLowerCase().includes(q) || a.bundleID.toLowerCase().includes(q);
    });
    return S.appSort === "size"
      ? apps.slice().sort((a, b) => b.size - a.size)
      : apps.slice().sort((a, b) => a.name.localeCompare(b.name, UI_LOCALE));
  }

  function appCard(app) {
    const [c1, c2] = appColor(app.name);
    const initial = (app.name || "?").trim().charAt(0).toUpperCase();
    const iconMarkup = app.icon
      ? `<img class="app-icon-img" src="${app.icon}" alt="">`
      : `<div class="app-icon" style="background:linear-gradient(135deg,${c1},${c2})">${esc(initial)}</div>`;
    return `<div class="card app-card">
      <div class="app-top">
        ${iconMarkup}
        <div style="min-width:0;flex:1">
          <div class="app-name">${esc(app.name)}</div>
          <div class="app-meta">v${esc(app.version)} · ${esc(app.bundleID)}</div>
        </div>
        ${app.isSystem ? ICON("lock") : ""}
      </div>
      <div class="app-bottom">
        <div>
          <div class="app-size">${bytes(app.size)}</div>
          <div class="app-used">Ultimo uso: ${esc(app.lastUsed ? dateShort(app.lastUsed) : "mai")}</div>
        </div>
        ${app.isSystem
          ? statusPill("Sistema", "gray")
          : `<button class="btn secondary small" data-action="uninstall-open" data-id="${esc(app.id)}">Disinstalla</button>`}
      </div>
      ${!app.isSystem && (app.leftovers || []).length ? `<div class="app-leftovers">${ICON("sparkles")} ${app.leftovers.length} residui · ${bytes(app.leftoversSize)}</div>` : ""}
    </div>`;
  }

  function appsGridHTML() {
    const list = filteredApps();
    if (!list.length) return `<div class="summary-sub" style="padding:20px;text-align:center">Nessuna app corrisponde alla ricerca.</div>`;
    return list.map(appCard).join("");
  }

  function renderApps() {
    const s = S.snap;
    const apps = s.apps || [];
    let body = "";
    if (!apps.length) {
      body = S.scanning && S.activeModule === "applications" ? progressCard("applications") : emptyState("grid", "Inventario non ancora caricato", "Leggo le app in /Applications e ~/Applications, con dimensioni e identificativo del bundle.", `<button class="btn" data-action="scan" data-module="applications">${ICON("refresh")} Carica applicazioni</button>`, "blue");
    } else {
      const total = apps.reduce((a, x) => a + x.size, 0);
      body = `${progressCard("applications")}
      <div class="card summary">
        <div class="metrics-inline">
          ${metric("grid", "blue", String(apps.length), "App installate")}
          <span class="divider-v"></span>
          ${metric("drive", "violet", bytes(total), "Spazio totale")}
          <span class="divider-v"></span>
          ${metric("lock", "gray", String(apps.filter((a) => a.isSystem).length), "Di sistema")}
        </div>
        <div class="summary-actions"></div>
      </div>
      <div class="apps-toolbar">
        <div class="search">${ICON("search")}<input id="app-search" placeholder="Cerca app" value="${esc(S.appSearch)}"></div>
        <button class="btn secondary small" data-action="app-sort">${ICON("refresh")} ${S.appSort === "size" ? "Per dimensione" : "Per nome"}</button>
        <span class="summary-sub" id="apps-count">${filteredApps().length} app</span>
      </div>
      <div class="apps-grid" id="apps-grid">${appsGridHTML()}</div>`;
    }
    return `${pageHead("Gestione", "Applicazioni", "Inventario delle app installate, dimensioni e residui associati.", scanButton("applications", "Aggiorna"))}${body}`;
  }

  // ------------------------------------------------------------------
  // Privacy
  // ------------------------------------------------------------------

  function privacyGroups() {
    const items = S.snap?.privacy || [];
    const order = ["Safari", "Google Chrome", "Brave", "Microsoft Edge", "Arc", "Firefox", "Recenti di macOS"];
    const cats = [...new Set(items.map((x) => x.category))];
    cats.sort((a, b) => {
      const ia = order.indexOf(a), ib = order.indexOf(b);
      return (ia === -1 ? 99 : ia) - (ib === -1 ? 99 : ib);
    });
    return cats.map((cat) => {
      const groupItems = items.filter((x) => x.category === cat);
      return {
        id: cat,
        title: cat,
        items: groupItems,
        total: groupItems.reduce((a, x) => a + x.size, 0),
        icon: "eye",
        symbol: "eye",
        accent: cat === "Safari" ? "blue" : cat === "Google Chrome" ? "amber" : cat === "Brave" ? "pink" : cat === "Firefox" ? "danger" : "mint",
        explanation: "Cache e dati del browser"
      };
    });
  }

  function renderPrivacy() {
    const s = S.snap;
    const items = s.privacy || [];
    let body = "";
    if (!items.length) {
      body = S.scanning && S.activeModule === "privacy" ? progressCard("privacy") : emptyState("eye", "Nessun dato trovato", "Avvia la scansione per vedere cache e cronologie di Safari, Chrome, Brave, Edge, Arc e Firefox.", `<button class="btn" data-action="scan" data-module="privacy">${ICON("refresh")} Scansiona ora</button>`, "mint");
    } else {
      const selected = selectedInfo("privacy");
      const total = items.reduce((a, x) => a + x.size, 0);
      body = `${progressCard("privacy")}
      <div class="card summary">
        ${miniRing(total ? selected.size / total : 0, bytes(total), "totali")}
        <div class="summary-main">
          <div class="summary-title">${items.length} elementi · ${bytes(total)}</div>
          <div class="summary-sub">Selezionati ${selected.count} · ${bytes(selected.size)}</div>
        </div>
        <div class="summary-actions">
          <button class="btn secondary small" data-action="select-safe" data-scope="privacy">Seleziona cache sicure</button>
          <button class="btn ghost" data-action="select-all" data-scope="privacy" data-value="false">Deseleziona</button>
        </div>
      </div>
      <div class="banner blue">${ICON("info")}<div>Le cronologie e i cookie sono dati personali: eliminarli è irreversibile. Chiudi il browser prima di procedere.</div></div>
      <div class="stack">${privacyGroups().map((g) => groupCard("privacy", g)).join("")}</div>
      ${cleanupActionBar("privacy")}`;
    }
    return `${pageHead("Protezione", "Privacy", "Cache, cronologie e attività dei browser. Seleziona solo ciò che vuoi rimuovere.", scanButton("privacy"))}${body}`;
  }

  // ------------------------------------------------------------------
  // Malware
  // ------------------------------------------------------------------

  function renderMalware() {
    const s = S.snap;
    const m = s.malware;
    let body = "";
    if (!m) {
      body = S.scanning && S.activeModule === "malware" ? progressCard("malware") : emptyState("shield", "Protezione non avviata", "Il controllo cerca pattern noti di adware e programmi indesiderati, senza inviare dati a servizi esterni.", `<button class="btn" data-action="scan" data-module="malware">${ICON("shield")} Avvia controllo</button>`, "danger");
    } else {
      const findings = m.findings || [];
      const maxSeverity = findings.reduce((a, f) => Math.max(a, f.severityLevel ?? 0), 0);
      body = `${progressCard("malware")}
      <div class="card summary">
        <span class="icon-tile tint-${findings.length ? "danger" : "mint"}" style="width:64px;height:64px;border-radius:50%">${ICON(findings.length ? "warning" : "shield-check")}</span>
        <div class="summary-main">
          <div class="summary-title">${findings.length ? `${findings.length} elementi da verificare` : "Nessun rischio rilevato"}</div>
          <div class="summary-sub">${m.scanned} elementi controllati in ${Number(m.duration || 0).toFixed(1)} s</div>
          <div class="summary-pills">${statusPill("Adware / PUP", "amber")} ${statusPill("Nessun dato inviato", "mint")}</div>
        </div>
        ${findings.length ? `<div style="text-align:right"><div class="detail-label">Gravità massima</div><div style="font-family:ui-rounded,sans-serif;font-size:16px;font-weight:700;color:${maxSeverity >= 2 ? "#d63b3b" : "#b57912"}">${maxSeverity >= 2 ? "Alta" : maxSeverity === 1 ? "Media" : "Bassa"}</div></div>` : ""}
      </div>
      ${findings.length ? `<div class="section-head"><div><div class="section-title">Elementi sospetti</div><div class="section-sub">Verifica il percorso prima di mettere in quarantena</div></div><button class="btn danger small" data-action="quarantine-all">${ICON("shield")} Metti tutto in quarantena</button></div>
      <div class="stack">${findings.map((f) => `<div class="card pad">
        <div style="display:flex;align-items:center;gap:12px">
          <span class="file-ico ${f.severityLevel >= 2 ? "pink" : "amber"}">${ICON("warning")}</span>
          <div style="flex:1;min-width:0">
            <div class="row-name"><span class="name">${esc(f.name)}</span> ${statusPill(`Gravità ${f.severity.toLowerCase()}`, f.severityLevel >= 2 ? "danger" : "amber")}</div>
            <div class="row-detail">${esc(f.reason)}</div>
            <div class="code" style="margin-top:3px">${esc(f.path)}</div>
          </div>
          <button class="icon-btn" data-action="reveal" data-path="${enc(f.path)}">${ICON("folder")}</button>
          ${f.canQuarantine ? `<button class="btn secondary small" data-action="quarantine-one" data-id="${esc(f.id)}">Quarantena</button>` : statusPill("Richiede admin", "gray")}
        </div>
      </div>`).join("")}</div>` : emptyState("check", "Nessuna minaccia rilevata", `Ho controllato ${m.scanned} elementi tra agenti di avvio, plugin ed estensioni. La scansione è euristica e non sostituisce un antivirus.`, `<button class="btn secondary" data-action="scan" data-module="malware">Ripeti scansione</button>`, "mint")}
      <div class="card pad" style="margin-top:16px">
        <div class="section-title">Come funziona il controllo</div>
        <div class="grid-3" style="margin-top:12px;gap:18px">
          <div class="dotline" style="align-items:flex-start">${ICON("gear")}<span><b style="color:var(--text)">Agenti di avvio</b><br>LaunchAgents e LaunchDaemons con nomi o programmi sospetti.</span></div>
          <div class="dotline" style="align-items:flex-start">${ICON("app")}<span><b style="color:var(--text)">Estensioni</b><br>Plugin browser e estensioni Chrome/Safari note come indesiderate.</span></div>
          <div class="dotline" style="align-items:flex-start">${ICON("shield")}<span><b style="color:var(--text)">Quarantena</b><br>Gli elementi vengono spostati in una cartella locale, mai eseguiti.</span></div>
        </div>
      </div>`;
    }
    return `${pageHead("Protezione", "Malware", "Controllo euristico di adware, PUP, agenti di avvio ed estensioni sospette.", scanButton("malware"))}${body}`;
  }

  // ------------------------------------------------------------------
  // Disco
  // ------------------------------------------------------------------

  function volumeCard(v) {
    const smartTone = /fail/i.test(v.smartStatus) ? "danger" : /verified/i.test(v.smartStatus) ? "mint" : "amber";
    return `<div class="card pad">
      <div class="volume-head">
        <div style="position:relative;width:72px;height:72px;flex:0 0 auto">${healthRing(v.healthScore, 72)}<div style="position:absolute;inset:0;display:grid;place-items:center;font-family:ui-rounded,sans-serif;font-size:18px;font-weight:700">${v.healthScore}</div></div>
        <div style="min-width:0;flex:1">
          <div class="volume-name">${esc(v.name)} ${v.isBoot ? statusPill("Avvio", "violet") : ""} ${statusPill(v.healthLabel, smartTone)}</div>
          <div class="volume-sub">${esc(v.mountPoint)} · ${esc(v.device)}</div>
          <div class="dotline" style="margin-top:4px"><span class="status-dot ${smartTone}"></span> S.M.A.R.T. ${esc(v.smartStatus)}</div>
        </div>
        <div class="volume-free"><b>${bytes(v.free)}</b><span>liberi di ${bytes(v.total)}</span></div>
      </div>
      <div class="progress-track" style="margin-top:14px;height:9px"><div class="progress-fill" style="width:${Math.min(100, (v.usedRatio || 0) * 100)}%;background:${v.usedRatio > 0.9 ? "linear-gradient(90deg,#ff5d5d,#ffb84d)" : "linear-gradient(90deg,#7c5cfc,#ff5fa2)"}"></div></div>
      <div class="volume-details">
        <div><div class="detail-label">Usato</div><div class="detail-value">${bytes(v.used)}</div></div>
        <div><div class="detail-label">Purgeable</div><div class="detail-value">${bytes(v.purgeable)}</div></div>
        <div><div class="detail-label">File system</div><div class="detail-value">${esc(v.fileSystem)}</div></div>
        <div><div class="detail-label">Tipo</div><div class="detail-value">${v.busProtocol === "Disk Image" ? "Immagine disco" : v.solidState ? "SSD" : "Disco"}</div></div>
        <div><div class="detail-label">FileVault</div><div class="detail-value">${v.fileVault ? "Attivo" : "Non attivo"}</div></div>
        <div><div class="detail-label">Accesso</div><div class="detail-value">${v.isReadOnly ? "Sola lettura" : "Lettura/scrittura"}</div></div>
      </div>
      ${v.isBoot ? `<div style="display:flex;align-items:center;gap:10px;margin-top:14px"><button class="btn secondary small" data-action="empty-trash">${ICON("trash")} Svuota Cestino</button><button class="btn ghost" data-action="open-disk">Apri Utility Disco</button><span class="spacer" style="flex:1"></span><span class="summary-sub">${pct(v.usedRatio)} occupato</span></div>` : ""}
    </div>`;
  }

  function renderDisk() {
    const vols = S.snap.volumes || [];
    const trashNotice = !S.snap.permission
      ? `<div class="banner amber" style="margin-bottom:14px">${ICON("lock")}<div><strong>Svuota Cestino richiede un permesso.</strong> Concedi Accesso completo al disco a CleanMyDevice, oppure autorizza Finder quando richiesto: l'app userà Finder come fallback. <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri Impostazioni</button></div></div>`
      : "";
    return `${pageHead("Dispositivi", "Salute disco", "Capacità, spazio purgeable, S.M.A.R.T. e volumi montati.",
      `<button class="btn secondary small" data-action="refresh-volumes">${ICON("refresh")} Aggiorna</button><button class="btn small" data-action="open-disk">Utility Disco</button>`)}
      ${trashNotice}
      ${!vols.length ? emptyState("heart", "Lettura dei volumi", "Sto interrogando diskutil per capacità e stato S.M.A.R.T.", `<button class="btn" data-action="refresh-volumes">Riprova</button>`, "blue") : vols.map(volumeCard).join("")}
      <div class="banner blue" style="margin-top:14px">${ICON("info")}<div>Lo spazio purgeable è la parte che macOS può liberare automaticamente. Per formattare o partizionare un disco esterno apri <button class="btn ghost" data-action="nav" data-route="diskUtility">Utility disco</button>.</div></div>`;
  }

  const DISK_FORMATS = [
    ["APFS", "APFS · solo Mac"], ["ExFAT", "ExFAT · Mac e Windows"],
    ["JHFS+", "Mac OS Extended (Journaled)"], ["MS-DOS FAT32", "MS-DOS (FAT32)"]
  ];

  function renderDiskUtility() {
    const disks = S.snap.diskUtilityDisks || [];
    const selected = disks.find((d) => d.device === S.diskUtility.device)
      || disks.find((d) => !d.isRunningDisk) || disks[0];
    const busy = !!S.snap.diskUtilityBusy;
    const count = Number(S.diskUtility.partitionCount || 2);
    const confirmation = S.diskUtility.confirm;
    const partitionFields = Array.from({ length: count }, (_, i) => {
      const n = i + 1;
      const isLast = i === count - 1;
      return `<div class="card pad" style="margin-top:10px">
        <div class="section-title">Partizione ${n}${isLast ? " · spazio rimanente" : ""}</div>
        <div class="grid-3" style="margin-top:10px">
          <label><span class="filter-label">Nome volume</span><input class="filter-input" data-input="du-part-${n}-name" maxlength="32" value="Partizione ${n}"></label>
          <label><span class="filter-label">Formato</span><select class="filter-select" data-input="du-part-${n}-format">${DISK_FORMATS.map(([value, label]) => `<option value="${value}" ${value === "ExFAT" ? "selected" : ""}>${label}</option>`).join("")}</select></label>
          <label><span class="filter-label">Dimensione</span><input class="filter-input" data-input="du-part-${n}-size" value="${isLast ? "R" : "100G"}" ${isLast ? "readonly" : "placeholder=\"es. 200G\""}></label>
        </div>
      </div>`;
    }).join("");
    const targetControl = `<label style="display:block;margin-bottom:14px"><span class="filter-label">Disco esterno</span>
      <select class="filter-select" data-input="du-disk" ${busy || !disks.length ? "disabled" : ""}>
        ${disks.length ? disks.map((d) => `<option value="${esc(d.device)}" data-identity="${enc(d.identity)}" ${selected?.device === d.device ? "selected" : ""} ${d.isRunningDisk ? "disabled" : ""}>${esc(d.name)} · ${esc(d.device)} · ${bytes(d.size)}${d.isRunningDisk ? " · in uso" : ""}</option>`).join("") : `<option>Nessun disco esterno disponibile</option>`}
      </select><span class="summary-sub">Sono mostrati solo dischi esterni fisici. Il disco in uso per sistema o app è escluso.</span></label>`;
    const confirmationPanel = confirmation ? `<div class="card pad" style="margin-top:16px;border:1px solid rgba(255,95,95,.45)">
      <div class="section-title" style="color:var(--danger,#d84b52)">Conferma cancellazione di tutti i dati</div>
      <p class="summary-sub" style="margin:8px 0 12px">Stai per ${confirmation.command === "disk-utility-format" ? "formattare" : "partizionare"} <b>${esc(confirmation.name)}</b> (<code>${esc(confirmation.device)}</code>).<br>${esc(confirmation.details)}<br>Tutti i volumi e i dati presenti sul disco verranno eliminati.</p>
      <label><span class="filter-label">Digita <code>${esc(confirmation.device)}</code> per confermare</span><input class="filter-input" data-input="du-confirm-id" autocomplete="off" spellcheck="false" value="${esc(S.diskUtility.typed)}" placeholder="${esc(confirmation.device)}"></label>
      <div style="display:flex;gap:8px;margin-top:12px"><button class="btn secondary" data-action="du-cancel">Annulla</button><button class="btn danger" data-action="du-confirm" ${S.diskUtility.typed !== confirmation.device || busy ? "disabled" : ""}>Continua e richiedi password</button></div>
    </div>` : "";

    return `${pageHead("Dispositivi", "Utility disco", "Formatta dischi esterni o crea più partizioni, con conferma esplicita.", `<button class="btn secondary small" data-action="du-refresh">${ICON("refresh")} Aggiorna dischi</button>`)}
      <div class="banner amber" style="margin-bottom:14px">${ICON("warning")}<div><b>Attenzione: l’operazione elimina i dati del disco scelto.</b> Verifica il nome e la capacità, salva prima ciò che vuoi conservare e collega l’alimentazione se necessario. CleanMyDevice non esegue operazioni finché non confermi l’identificativo.</div></div>
      <div class="card pad">
        ${targetControl}
        <div class="filter-row"><span class="filter-label">Operazione</span><div class="chips">
          <button class="chip ${S.diskUtility.mode === "format" ? "on" : ""}" data-action="du-mode" data-mode="format">Formatta disco</button>
          <button class="chip ${S.diskUtility.mode === "partition" ? "on" : ""}" data-action="du-mode" data-mode="partition">Crea partizioni</button>
        </div></div>
        ${S.diskUtility.mode === "format" ? `<div class="grid-3" style="margin-top:14px">
          <label><span class="filter-label">Nome volume</span><input class="filter-input" data-input="du-name" maxlength="32" value="CleanMyDevice"></label>
          <label><span class="filter-label">Formato</span><select class="filter-select" data-input="du-format">${DISK_FORMATS.map(([value, label]) => `<option value="${value}" ${value === "ExFAT" ? "selected" : ""}>${label}</option>`).join("")}</select></label>
          <label><span class="filter-label">Schema partizioni</span><select class="filter-select" data-input="du-scheme"><option value="GPT">GUID (consigliato)</option><option value="MBR">Master Boot Record</option></select></label>
        </div>` : `<div class="grid-2" style="margin-top:14px"><label><span class="filter-label">Numero di partizioni</span><select class="filter-select" data-input="du-partition-count"><option value="2" ${count === 2 ? "selected" : ""}>2</option><option value="3" ${count === 3 ? "selected" : ""}>3</option></select></label><label><span class="filter-label">Schema partizioni</span><select class="filter-select" data-input="du-scheme"><option value="GPT">GUID (consigliato)</option><option value="MBR">Master Boot Record</option></select></label></div>${partitionFields}`}
        <div class="summary-actions" style="margin-top:16px"><button class="btn danger" data-action="du-review" ${!selected || selected.isRunningDisk || busy ? "disabled" : ""}>${busy ? `<span class="spinner"></span> Operazione in corso…` : "Rivedi e conferma"}</button></div>
      </div>${confirmationPanel}
      <div class="banner blue" style="margin-top:14px">${ICON("info")}<div>Il permesso di amministratore viene richiesto da macOS solo dopo la conferma. Se macOS non permette di leggere un disco, <button class="btn ghost" data-action="open-fda" style="margin-left:4px">apri le impostazioni dei permessi</button> e attiva CleanMyDevice in Accesso completo al disco (aggiungila con + se non compare); poi riavvia l’app. Il disco che ospita CleanMyDevice o il disco di avvio non è selezionabile.</div></div>`;
  }

  // ------------------------------------------------------------------
  // Telefono
  // ------------------------------------------------------------------

  function androidCard(d) {
    return `<div class="card pad">
      <div style="display:flex;align-items:center;gap:14px">
        <span class="icon-tile tint-mint" style="width:50px;height:50px;border-radius:14px">${ICON("phone")}</span>
        <div style="flex:1;min-width:0">
          <div class="volume-name" style="font-size:15px">${esc(d.name)} ${statusPill(d.connectionLabel, d.connection === "connected" ? "mint" : "amber")}</div>
          <div class="code">${esc(d.model)} · ${esc(d.osVersion)} · ${esc(d.serial)}</div>
        </div>
        <div class="volume-free"><b>${bytes(d.storageFree)}</b><span>liberi</span></div>
      </div>
      ${d.storageTotal > 0 ? `<div class="progress-track" style="margin-top:13px"><div class="progress-fill" style="width:${Math.min(100, (d.usedRatio || 0) * 100)}%;background:linear-gradient(90deg,#35d6a4,#38c6f4)"></div></div>` : ""}
      ${(d.folders || []).length ? `<div class="grid-2" style="margin-top:12px;gap:6px">${d.folders.map((f) => `<div class="dotline" style="justify-content:space-between;padding:5px 8px;border-radius:8px;background:rgba(255,255,255,.5)">${ICON("folder")} ${esc(f.name)} <b style="margin-left:auto">${bytes(f.size)}</b></div>`).join("")}</div>` : ""}
      ${d.connection === "connected" ? `<div style="display:flex;align-items:center;gap:9px;margin-top:14px"><button class="btn secondary small" data-action="phone-backup" data-id="${esc(d.id)}">${ICON("photo")} Backup foto e video</button><button class="btn secondary small" data-action="phone-trim" data-id="${esc(d.id)}">${ICON("sparkles")} Ripulisci cache app</button><span class="summary-sub" style="margin-left:auto">${esc(d.note)}</span></div>` : `<div class="banner amber" style="margin-top:12px">${ICON("warning")}<div>${esc(d.note)}</div></div>`}
    </div>`;
  }

  function iosCard(d) {
    return `<div class="card pad">
      <div style="display:flex;align-items:center;gap:14px">
        <span class="icon-tile tint-violet" style="width:50px;height:50px;border-radius:14px">${ICON("phone")}</span>
        <div style="flex:1;min-width:0">
          <div class="volume-name" style="font-size:15px">${esc(d.name)} ${statusPill(d.connectionLabel, d.connection === "connected" ? "mint" : "blue")}</div>
          <div class="code">${esc(d.model)} · ${esc(d.osVersion)}</div>
          <div class="summary-sub" style="margin-top:3px">${esc(d.note)}</div>
        </div>
        ${d.storageTotal > 0 ? `<div class="volume-free"><b>${bytes(d.storageFree)}</b><span>liberi</span></div>` : ""}
      </div>
    </div>`;
  }

  function backupRow(b) {
    return `<div class="card pad" style="padding:14px">
      <div style="display:flex;align-items:center;gap:12px">
        <span class="file-ico amber">${ICON("drive")}</span>
        <div style="flex:1;min-width:0">
          <div class="row-name"><span class="name">${esc(b.deviceName)}</span></div>
          <div class="row-detail">${esc(b.productType)} · iOS ${esc(b.osVersion)} · ${esc(dateFull(b.lastBackup))}</div>
        </div>
        <span class="row-size">${bytes(b.size)}</span>
        <button class="icon-btn" data-action="reveal" data-path="${enc(b.path)}">${ICON("folder")}</button>
        <button class="btn secondary small" data-action="backup-delete" data-path="${enc(b.path)}">Elimina backup</button>
      </div>
    </div>`;
  }

  function renderPhone() {
    const p = S.snap.phone;
    let body = "";
    if (!p) {
      body = emptyState("phone", "Cerca dispositivi", "CleanMyDevice rileva Android con ADB e iPhone/iPad via USB. I backup iOS locali sono sempre analizzabili.", `<button class="btn" data-action="phone-refresh">${ICON("refresh")} Cerca ora</button>`, "mint");
    } else {
      const android = (p.devices || []).filter((d) => d.platform === "android");
      const ios = (p.devices || []).filter((d) => d.platform === "ios");
      body = `${(p.notes || []).length ? `<div class="banner blue" style="margin-bottom:14px">${ICON("info")}<div>${p.notes.map(esc).join("<br>")}</div></div>` : ""}
      ${p.phoneBusy || S.snap.phoneBusy ? `<div class="card progress-card"><span class="spinner"></span><div class="progress-main"><div class="progress-text">Operazione sul telefono in corso…</div></div></div>` : ""}
      ${android.length ? `<div class="section-head"><div><div class="section-title">Android</div><div class="section-sub">Collegamento ADB</div></div></div><div class="stack">${android.map(androidCard).join("")}</div>` : ""}
      ${ios.length ? `<div class="section-head" style="margin-top:16px"><div><div class="section-title">iPhone / iPad</div><div class="section-sub">Collegamento USB</div></div></div><div class="stack">${ios.map(iosCard).join("")}</div>` : ""}
      ${(p.backups || []).length ? `<div class="section-head" style="margin-top:16px"><div><div class="section-title">Backup iOS locali</div><div class="section-sub">Salvati in ~/Library/Application Support/MobileSync/Backup</div></div></div><div class="stack">${p.backups.map(backupRow).join("")}</div>` : ""}
      ${!(p.devices || []).length && !(p.backups || []).length ? emptyState("cable", "Nessun dispositivo", "Collega un telefono con un cavo, sbloccalo e autorizza il computer. Per Android serve il debug USB; per iPhone serve “Fidati di questo computer”.", `<button class="btn" data-action="phone-refresh">${ICON("refresh")} Cerca dispositivi</button>`, "mint") : ""}`;
    }
    return `${pageHead("Dispositivi", "Telefono", "Analizza Android via ADB e gestisci i backup iPhone/iPad sul Mac.", `<button class="btn small" data-action="phone-refresh" ${S.snap.phoneBusy ? "disabled" : ""}>${ICON("refresh")} Aggiorna</button>`)}
      ${body}
      <div class="card pad" style="margin-top:16px">
        <div class="section-title">Preparare il telefono</div>
        <div class="grid-3" style="margin-top:12px;gap:18px">
          <div class="dotline" style="align-items:flex-start"><span class="pill violet">1</span><span><b style="color:var(--text)">Collega il cavo</b><br>Sblocca il telefono e scegli “Fidati” se richiesto.</span></div>
          <div class="dotline" style="align-items:flex-start"><span class="pill violet">2</span><span><b style="color:var(--text)">Autorizza</b><br>Android: attiva Debug USB nelle opzioni sviluppatore.</span></div>
          <div class="dotline" style="align-items:flex-start"><span class="pill violet">3</span><span><b style="color:var(--text)">Scegli l'azione</b><br>Backup foto, trim cache o gestione backup iOS.</span></div>
        </div>
        <div class="summary-sub" style="margin-top:10px">iOS non consente la cancellazione diretta di foto e messaggi da un'app macOS senza strumenti aggiuntivi. CleanMyDevice lavora sui backup locali e ti guida a usare Finder.</div>
      </div>`;
  }

  // ------------------------------------------------------------------
  // Recupero
  // ------------------------------------------------------------------

  function confidencePill(value) {
    const v = Number(value) || 0;
    return statusPill(`${Math.round(v * 100)}%`, v > 0.7 ? "mint" : "amber");
  }

  const PERIODS = [["all", "Sempre"], ["1", "24 ore"], ["7", "7 giorni"], ["30", "30 giorni"], ["365", "1 anno"], ["custom", "Intervallo"]];

  function recoveryVisible() {
    const list = S.snap.recovery?.candidates || [];
    const f = S.rec;
    const q = f.q.trim().toLowerCase();
    let from = null, to = null;
    if (f.period === "custom") {
      if (f.from) from = new Date(f.from + "T00:00:00").getTime();
      if (f.to) to = new Date(f.to + "T23:59:59").getTime();
    } else if (f.period !== "all") {
      from = Date.now() - Number(f.period) * 86400000;
    }
    return list.filter((c) => {
      if (f.cats.size && !f.cats.has(c.category)) return false;
      if (q && !String(c.name).toLowerCase().includes(q) && !String(c.ext).includes(q)) return false;
      if (from || to) {
        const t = c.date ? new Date(c.date).getTime() : null;
        if (t == null) return false;
        if (from && t < from) return false;
        if (to && t > to) return false;
      }
      return true;
    });
  }

  function pruneRecoverySelection() {
    const visible = new Set(recoveryVisible().map((c) => c.id));
    for (const id of [...S.selected.recovery]) if (!visible.has(id)) S.selected.recovery.delete(id);
  }

  function renderRecovery() {
    const s = S.snap;
    const r = s.recovery;
    const mode = s.recoveryMode || "trash";
    const dest = s.recoveryDestination;
    const recoveryTargets = s.recoveryTargets || [];
    const recoveryTarget = recoveryTargets.find((target) => target.id === s.recoveryTarget);
    const modes = [
      ["raw", "drive", "Disco / SSD", "Cerca contenuti ricostruibili nei blocchi non associati ai file correnti."],
      ["trash", "trash", "Cestino", "File eliminati ancora nel Cestino di tutti i dischi: nome, tipo e contenuto intatti."],
      ["backup", "clock-arrow", "Eliminati dal disco", "File cancellati definitivamente ma presenti nell'ultimo backup Time Machine o snapshot APFS."],
      ["image", "drive", "Immagine disco", "Ricostruisce file riconosciuti da un'immagine .dmg/.img/.iso."]
    ];
    let body = `${progressCard("recovery")}
      ${mode === "trash" && !s.permission ? `<div class="banner amber" style="margin-bottom:12px">${ICON("lock")}<div><b>Accesso al Cestino limitato.</b> Avviando la ricerca, macOS può chiedere la password amministratore per riprovare. Se alcune cartelle restano bloccate, attiva Accesso completo al disco e riavvia l’app. <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri Accesso completo</button></div></div>` : ""}
      ${mode === "raw" ? `<div class="banner amber" style="margin-bottom:12px">${ICON("warning")}<div><b>Scansione grezza in sola lettura.</b> Richiede sia Accesso completo al disco sia l’autorizzazione amministratore di macOS: sono permessi distinti. ${!s.permission ? `Attiva Accesso completo al disco per CleanMyDevice in Impostazioni di Sistema, poi riavvia l’app. <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri permessi</button><button class="btn ghost" data-action="relaunch" style="margin-left:4px">Riavvia app</button><br>` : ""}La mappatura esclude i blocchi dei file attuali che il file system consente di identificare; firme residue e metadati possono produrre candidati da verificare. Salva sempre su un disco fisico diverso.</div></div>` : ""}
      <div class="grid-4 recovery-modes" style="margin-bottom:14px">${modes.map(([key, icon, title, desc]) => `
        <button class="card pad mode-card ${mode === key ? "on" : ""}" data-action="rec-mode" data-mode="${key}" style="text-align:left;cursor:pointer;border:${mode === key ? "2px solid #7c5cfc" : "1px solid transparent"}">
          <div style="display:flex;align-items:center;gap:10px;margin-bottom:8px"><span class="icon-tile sm tint-violet">${ICON(icon)}</span><b style="font-size:14px">${title}</b></div>
          <div class="summary-sub">${desc}</div>
        </button>`).join("")}
      </div>
      <div class="card pad" style="display:flex;align-items:center;gap:12px;margin-bottom:14px">
        <div style="flex:1;min-width:0">
          <div style="font-size:13px;font-weight:650">${mode === "image" ? (s.recoverySource ? esc(s.recoverySource.split("/").pop()) : "Nessuna immagine selezionata") : mode === "trash" ? "Cestino di Macintosh HD e dei dischi esterni" : mode === "backup" ? "Time Machine / snapshot APFS locale" : (recoveryTarget ? `${esc(recoveryTarget.name)} · ${esc(recoveryTarget.fileSystem)} · ${bytes(recoveryTarget.size)}` : "Nessun volume montato disponibile")}</div>
          <div class="summary-sub">Destinazione: ${dest ? esc(dest.replace(/^.*?\/Users\/[^/]+/, "~")) : "da scegliere (consigliato un disco diverso dalla sorgente)"}</div>
        </div>
        ${mode === "raw" ? `<div class="recovery-target-picker"><select data-input="recovery-target" aria-label="Volume da recuperare" ${recoveryTargets.length ? "" : "disabled"}>${recoveryTargets.length ? recoveryTargets.map((target) => `<option value="${esc(target.id)}" ${target.id === s.recoveryTarget ? "selected" : ""}>${esc(target.name)} · ${esc(target.fileSystem)}${target.encrypted ? " · cifrato" : ""}</option>`).join("") : `<option>Nessun volume disponibile</option>`}</select><button class="btn ghost small" data-action="refresh-recovery-targets" title="Aggiorna volumi" ${s.recoveryTargetsRefreshing ? "disabled" : ""}>${s.recoveryTargetsRefreshing ? "Aggiorno…" : "Aggiorna"}</button></div>` : ""}
        ${mode === "image" ? `<button class="btn secondary small" data-action="pick-source" data-kind="image">${ICON("drive")} Scegli immagine</button>` : ""}
        <button class="btn secondary small" data-action="pick-dest">${ICON("folder")} Destinazione</button>
        <button class="btn small" data-action="recovery-scan" ${S.scanning || (mode === "image" && !s.recoverySource) || (mode === "raw" && (!recoveryTarget || !s.permission)) ? "disabled" : ""}>${ICON("search")} ${r ? "Cerca di nuovo" : mode === "raw" ? "Cerca file cancellati" : "Cerca file eliminati"}</button>
      </div>`;

    if (r) {
      const all = r.candidates || [];
      const visible = recoveryVisible();
      const info = selectedInfo("recovery");
      const count = (cat) => all.filter((c) => c.category === cat).length;
      const accessProblem = mode === "trash" && (r.errors || []).some((e) => /permission|permitted|denied|permess|accesso|leggibile/i.test(e));
      const errors = (r.errors || []).map((e) => `<div class="banner amber" style="margin-bottom:10px">${ICON("info")}<div>${esc(e)}${accessProblem ? ` <button class="btn ghost" data-action="open-fda" style="margin-left:6px">Apri Accesso completo</button>` : ""}</div></div>`).join("");
      body += errors;
      if (!all.length) {
        body += emptyState("search", mode === "raw" ? "Nessun candidato trovato" : "Nessun file eliminato recuperabile", accessProblem ? "Non ho potuto leggere uno o più Cestini. Concedi Accesso completo al disco e ripeti la ricerca." : mode === "trash" ? "Il Cestino è vuoto su tutti i dischi." : mode === "backup" ? "Collega il disco di Time Machine e riprova." : mode === "raw" ? "Non ho trovato firme integre nei blocchi analizzati. TRIM, sovrascrittura, cifratura o frammentazione possono aver reso i dati irrecuperabili." : "Nell'immagine non ci sono file integri.", "", "violet");
      } else {
        body += `<div class="card filters">
          <div class="filter-row"><span class="filter-label">Tipologia</span><div class="chips">
            ${chip("Tutte", !S.rec.cats.size, "rec-cat", 'data-cat="all"', all.length)}
            ${FILE_CATS.map(([k, l]) => count(k) ? chip(l, S.rec.cats.has(k), "rec-cat", `data-cat="${k}"`, count(k)) : "").join("")}
          </div></div>
          <div class="filter-row"><span class="filter-label">${mode === "backup" ? "Modificato" : "Eliminato"}</span><div class="chips">
            ${PERIODS.map(([k, l]) => chip(l, S.rec.period === k, "rec-period", `data-period="${k}"`)).join("")}
          </div>
          ${S.rec.period === "custom" ? `<input type="date" class="filter-input" style="min-width:0" data-input="rec-from" value="${esc(S.rec.from)}"> – <input type="date" class="filter-input" style="min-width:0" data-input="rec-to" value="${esc(S.rec.to)}">` : ""}
          </div>
          <div class="filter-row"><span class="filter-label">Nome</span><input class="filter-input" data-input="rec-q" placeholder="Cerca per nome o estensione (es. jpg)" value="${esc(S.rec.q)}"></div>
        </div>
        <div class="section-head"><div><div class="section-title">${visible.length} di ${all.length} ${mode === "raw" ? "candidati trovati" : "file recuperabili"} · ${bytes(visible.reduce((a, c) => a + (c.size || 0), 0))}</div><div class="section-sub">${mode === "trash" ? "Il ripristino sposta il file fuori dal Cestino" : mode === "backup" ? "Il recupero copia il file dal backup, che resta intatto" : mode === "raw" ? "Contenuti ricostruiti per firma: il nome originale non è disponibile e l’integrità va verificata" : "Nome originale non disponibile: il file è ricostruito dal contenuto"}</div></div>
          <button class="btn ghost" data-action="rec-select-visible">${info.count && info.count === visible.length ? "Deseleziona" : "Seleziona visibili"}</button></div>
        <div class="card group"><div class="group-body">${visible.slice(0, S.rec.limit).map((c) => `<div class="row">
          <button class="check ${S.selected.recovery.has(c.id) ? "on" : ""}" data-action="toggle" data-scope="recovery" data-id="${esc(c.id)}"></button>
          <span class="file-ico violet">${ICON(catIcon(c.category))}</span>
          <span class="row-main">
            <span class="row-name"><span class="name">${esc(c.name)}</span>${statusPill(c.ext ? c.ext.toUpperCase() : c.categoryTitle, "violet", true)}</span>
            <span class="row-detail">${esc(c.categoryTitle)} · ${c.date ? esc(new Date(c.date).toLocaleString(UI_LOCALE, { dateStyle: "medium", timeStyle: "short" })) : "data sconosciuta"} · ${esc(c.originalPath ? "da " + c.originalPath.replace(/^.*?\/Users\/[^/]+/, "~").replace(/\/[^/]*$/, "") : c.note)}</span>
          </span>
          <span class="row-size">${bytes(c.size)}</span>
          ${mode === "raw" ? "" : `<button class="icon-btn row-action" data-action="reveal" data-path="${enc(c.source)}" style="border:0;background:transparent;width:26px;height:26px">${ICON("folder")}</button>`}
        </div>`).join("") || `<div class="row"><span class="summary-sub">Nessun file corrisponde ai filtri.</span></div>`}</div></div>
        ${visible.length > S.rec.limit ? `<div class="more-row"><button class="btn secondary small" data-action="rec-more">Mostra altri ${Math.min(200, visible.length - S.rec.limit)}</button></div>` : ""}`;
      }
    } else if (!S.scanning) {
      body += emptyState("recovery", mode === "raw" ? "Cerca contenuti rimasti sul disco" : "Recupera i file eliminati", mode === "raw" ? "Scegli il volume che conteneva i file. La scansione legge il disco senza modificarlo e cerca firme ricostruibili; non può garantire che i dati non siano stati sovrascritti o rimossi da TRIM." : "Scegli dove cercare e premi Cerca file eliminati. Vengono mostrati solo i file che è davvero possibile recuperare, con nome e tipologia.", `<button class="btn" data-action="recovery-scan" ${mode === "raw" && !s.permission ? "disabled" : ""}>${ICON("search")} ${mode === "raw" ? "Cerca file cancellati" : "Cerca file eliminati"}</button>`, "violet");
    }

    body += `<div class="card pad" style="margin-top:14px">
      <div class="dotline" style="align-items:flex-start">${ICON("warning")}<div><b style="color:var(--text)">Cosa è recuperabile</b><br>${mode === "raw" ? "La scansione cerca JPEG, PNG, GIF, PDF, MP4, ZIP e database SQLite nei blocchi non associati ai file attuali. Metadati e residui possono generare candidati non validi; file frammentati e formati non riconosciuti potrebbero non essere ricostruiti. APFS cifrato e SSD con TRIM possono impedire il recupero. I nomi originali non sono disponibili." : "Su SSD/APFS macOS può liberare i blocchi dopo lo svuotamento del Cestino; quando il dispositivo li ha già cancellati, il recupero software non è possibile. Prova anche Time Machine o gli snapshot locali."}</div></div>
    </div>`;
    const selectedRecovery = selectedInfo("recovery");
    const restoreBtn = mode === "trash" && selectedRecovery.count && selectedRecovery.items.every((item) => !!item.originalPath)
      ? `<button class="btn secondary" data-action="recovery-restore-original" style="margin-right:8px">${ICON("clock-arrow")} Rimetti al suo posto</button>` : "";
    return `${pageHead("Strumenti", "Recupero file", "Recupera anche file rimossi dal Cestino, se i relativi blocchi sono ancora leggibili.", "")}${body}${actionBar("recovery", "Recupera selezionati", "recovery-recover", restoreBtn)}`;
  }


  // ------------------------------------------------------------------
  // Impostazioni
  // ------------------------------------------------------------------

  function renderSettings() {
    const s = S.snap;
    const exclusions = s.exclusions || [];
    const quarantine = s.quarantine || [];
    const exclusionRows = exclusions.length
      ? exclusions.map((path) => `<div class="quarantine-row">
          <span class="file-ico violet">${ICON("folder")}</span>
          <div class="row-main"><div class="row-name"><span class="name">${esc(path.split("/").pop() || path)}</span></div><div class="row-detail code">${esc(path)}</div></div>
          <button class="btn ghost" data-action="remove-exclusion" data-path="${enc(path)}">Rimuovi</button>
        </div>`).join("")
      : `<div class="empty-inline">${ICON("check")} Nessuna esclusione. Le cartelle che aggiungi qui non verranno mai toccate.</div>`;

    const quarantineRows = quarantine.length
      ? quarantine.map((entry) => `<div class="quarantine-row">
          <span class="file-ico amber">${ICON("shield")}</span>
          <div class="row-main">
            <div class="row-name"><span class="name">${esc(entry.name)}</span><span class="pill amber">${bytes(entry.size)}</span></div>
            <div class="row-detail code">${esc(entry.originalPath)}</div>
          </div>
          <button class="btn secondary small" data-action="restore-quarantine" data-path="${enc(entry.quarantinedPath)}">Ripristina</button>
        </div>`).join("")
      : `<div class="empty-inline">${ICON("check")} Nessun elemento in quarantena.</div>`;

    return `${pageHead("CleanMyDevice", "Impostazioni", "Permessi, sicurezza, esclusioni e informazioni sul progetto.", `<button class="btn secondary small" data-action="about">${ICON("info")} Informazioni</button>`)}
      <div class="card pad" style="margin-bottom:14px">
        <div class="section-head" style="margin:0;align-items:center">
          <div><div class="section-title">Lingua</div><div class="section-sub">Rileva la lingua del Mac in automatico o scegli tu quella dell'app.</div></div>
          <select class="filter-select" id="app-language" style="max-width:220px">
            <option value="auto" ${(s.language || "auto") === "auto" ? "selected" : ""}>Automatica (sistema)</option>
            <option value="it" ${s.language === "it" ? "selected" : ""}>Italiano</option>
            <option value="en" ${s.language === "en" ? "selected" : ""}>English</option>
          </select>
        </div>
      </div>

      <div class="card pad" style="margin-bottom:14px">
        <div style="display:flex;align-items:center;gap:12px">
          <span class="icon-tile tint-amber" style="width:42px;height:42px">${ICON("lock")}</span>
          <div style="flex:1"><div style="font-size:14px;font-weight:650">Accesso completo al disco</div><div class="summary-sub">${s.permission ? "Concesso: le cartelle protette sono leggibili." : "Non concesso: alcune aree saranno escluse."}</div></div>
          <div class="dotline"><span class="status-dot ${s.permission ? "mint" : "amber"}"></span>${s.permission ? "Attivo" : "Da attivare"}</div>
        </div>
        <div class="summary-sub" style="margin-top:10px">Serve per leggere Mail, Safari e altre aree protette da macOS. CleanMyDevice non usa sudo e non modifica i permessi di sistema.</div>
        <div style="display:flex;gap:9px;margin-top:12px"><button class="btn small" data-action="open-fda">Apri Impostazioni di sistema</button><button class="btn secondary small" data-action="permission-check">Ricontrolla</button><button class="btn secondary small" data-action="relaunch">Riavvia app</button></div>
      </div>

      <div class="card pad" style="margin-bottom:14px">
        <div class="section-head" style="margin:0 0 8px">
          <div><div class="section-title">Esclusioni</div><div class="section-sub">Cartelle che CleanMyDevice non deve mai analizzare né pulire</div></div>
          <button class="btn secondary small" data-action="add-exclusion">${ICON("folder")} Aggiungi cartella</button>
        </div>
        <div class="quarantine-list">${exclusionRows}</div>
      </div>

      <div class="grid-2" style="margin-bottom:14px">
        <div class="card pad">
          <div class="section-title" style="margin-bottom:10px">Manutenzione</div>
          <div style="display:flex;flex-direction:column;gap:8px">
            <div class="dotline" style="justify-content:space-between"><span>${ICON("trash")} Svuota il Cestino</span><button class="btn secondary small" data-action="empty-trash">Svuota</button></div>
            <div class="dotline" style="justify-content:space-between"><span>${ICON("doc")} Log locale</span><button class="btn secondary small" data-action="open-log">Apri</button></div>
            <div class="dotline" style="justify-content:space-between"><span>${ICON("disk")} Utility Disco</span><button class="btn secondary small" data-action="open-disk">Apri</button></div>
            <div class="dotline" style="justify-content:space-between"><span>${ICON("sparkles")} Introduzione</span><button class="btn secondary small" data-action="show-onboarding">Rivedi</button></div>
          </div>
        </div>
        <div class="card pad">
          <div class="section-title" style="margin-bottom:10px">Sicurezza e privacy</div>
          <div style="display:flex;flex-direction:column;gap:8px">
            <div class="dotline">${ICON("wifi-off")} Nessun dato inviato in rete</div>
            <div class="dotline">${ICON("key")} Nessun uso di sudo o root</div>
            <div class="dotline">${ICON("recovery")} Pulizia verso il Cestino quando possibile</div>
            <div class="dotline">${ICON("shield")} Quarantena locale con ripristino</div>
            <div class="dotline">${ICON("doc")} Log solo in ~/Library/Logs/CleanMyDevice.log</div>
          </div>
        </div>
      </div>

      <div class="card pad" style="margin-bottom:14px">
        <div class="section-head" style="margin:0 0 8px">
          <div><div class="section-title">Quarantena</div><div class="section-sub">Elementi sospetti spostati qui, mai eseguiti</div></div>
          <button class="btn ghost" data-action="open-quarantine">Apri cartella</button>
        </div>
        <div class="quarantine-list">${quarantineRows}</div>
      </div>

      <div class="card pad">
        <div style="display:flex;align-items:center;gap:14px">
          <span class="brand-mark" style="width:48px;height:48px;border-radius:14px">${ICON("sparkles")}</span>
          <div><div style="font-size:15px;font-weight:650">CleanMyDevice ${esc(s.version)}</div><div class="summary-sub" style="max-width:620px">Progetto indipendente e clean-room. Ispirato alle categorie funzionali di CleanMyMac e Disk Drill; nessun codice, asset o marchio di terzi.</div></div>
        </div>
      </div>`;
  }

  // ------------------------------------------------------------------
  // Modal
  // ------------------------------------------------------------------

  function closeModal() {
    $("#modal-layer").innerHTML = "";
    S.pending = null;
    S.duplicatePreview = null;
  }

  function openModal(html, wide = false) {
    $("#modal-layer").innerHTML = `<div class="modal-backdrop"><div class="modal ${wide ? "modal-wide" : ""}">${html}</div></div>`;
    window.CleanMyDeviceI18N?.apply($("#modal-layer"), UI_LOCALE);
  }

  function maybeShowOnboarding() {
    if (!S.snap || S.snap.onboardingSeen || S.onboardingShown) return;
    S.onboardingShown = true;
    setTimeout(openOnboarding, 450);
  }

  function openOnboarding() {
    const hasFDA = !!S.snap?.permission;
    openModal(`<div class="onboarding-head">
        <img class="onboarding-art" src="icons/smart.png" alt="">
        <div>
          <div class="eyebrow" style="margin-bottom:4px">Benvenuto</div>
          <h3 style="margin:0">CleanMyDevice, senza sorprese.</h3>
          <p style="margin-top:6px">Pulisce, protegge e recupera. Tu decidi cosa toccare.</p>
        </div>
      </div>
      <div class="onboarding-steps">
        <div class="onboarding-step"><span>1</span><div><b>Concedi i permessi</b><p>L'Accesso completo al disco serve per leggere cache, Mail e Safari senza modificare il sistema.</p></div></div>
        <div class="onboarding-step"><span>2</span><div><b>Scansiona in sola lettura</b><p>Nessun file viene eliminato durante la scansione. Vedi prima cosa occupa spazio.</p></div></div>
        <div class="onboarding-step"><span>3</span><div><b>Scegli tu</b><p>Le pulizie vanno nel Cestino, i malware in quarantena. Ogni azione chiede conferma.</p></div></div>
      </div>
      <div class="onboarding-note">${ICON("lock")} Nessuna rete, nessun dato inviato, nessun sudo.</div>
      <div class="modal-actions">
        ${!hasFDA ? `<button class="btn secondary" data-action="open-fda">Apri Accesso completo</button>` : ""}
        <button class="btn" data-action="onboarding-complete">${hasFDA ? "Inizia" : "Ho capito, inizia"}</button>
      </div>
      <div style="text-align:center;margin-top:10px"><button class="btn ghost" data-action="onboarding-complete">Più tardi</button></div>`);
  }

  function adviceFor(scope, id) {
    if (scope === "large") return (S.snap.large || []).find((x) => x.id === id)?.advice;
    if (scope === "smart") return (S.snap.large || []).find((x) => x.id === id)?.advice;
    if (scope === "duplicates") {
      for (const g of S.snap.duplicates || []) { const f = (g.files || []).find((x) => x.path === id); if (f) return f.advice; }
    }
    return null;
  }
  function riskyWarning(scope, info) {
    const advices = info.items.map((x) => adviceFor(scope, x.id)).filter(Boolean);
    const avoid = advices.filter((a) => a.verdict === "avoid").length;
    const review = advices.filter((a) => a.verdict === "review").length;
    if (!avoid && !review) return "";
    return `<div class="modal-warning">${ICON("warning")}<div>${avoid ? `<b>${avoid} file "Meglio evitare"</b> (sistema, app o database): rimuoverli può far smettere di funzionare un programma. ` : ""}${review ? `${review} file "Da valutare": controlla di non averne bisogno.` : ""}</div></div>`;
  }

  function openCleanModal(scope, requestedMode = "trash") {
    const info = selectedInfo(scope);
    if (!info.count) { showToast("Seleziona almeno un elemento", "info"); return; }
    const permanent = requestedMode === "permanent" || info.items.every((item) => item.permanent);
    const trashCount = info.items.filter((item) => item.permanent).length;
    const title = permanent ? "Eliminare definitivamente?" : "Spostare nel Cestino?";
    const message = permanent
      ? `${info.count} elementi (${bytes(info.size)}) verranno eliminati definitivamente. Non sarà possibile recuperarli.`
      : `${info.count} elementi (${bytes(info.size)}) verranno spostati nel Cestino e potranno essere ripristinati da Finder.`;
    const list = info.items.map((x) => `<div class="row"><span class="file-ico ${x.kind === "browserData" ? "mint" : "violet"}">${ICON(x.kind === "browserData" ? "eye" : "doc")}</span><span class="row-main"><span class="row-name"><span class="name">${esc(x.name)}</span>${x.permanent ? statusPill("Già nel Cestino", "danger") : ""}</span><span class="row-detail">${esc(x.path || "")}</span></span><span class="row-size">${bytes(x.size)}</span></div>`).join("");
    openModal(`<h3>${esc(title)}</h3><p>${esc(message)}</p>
      <div class="modal-list">${list}</div>
      ${permanent ? `<div class="modal-warning">${ICON("warning")}<div>Questa eliminazione è irreversibile. Controlla l'elenco prima di confermare.</div></div>` : trashCount ? `<div class="modal-warning">${ICON("warning")}<div>${trashCount} elementi sono già nel Cestino e verranno eliminati definitivamente; gli altri saranno spostati nel Cestino.</div></div>` : ""}
      ${info.items.some((item) => item.kind === "browserData") ? `<div class="banner blue">${ICON("info")}<div>La selezione include cronologia o cookie. I browser dovrebbero essere chiusi prima della pulizia.</div></div>` : ""}
      ${riskyWarning(scope, info)}
      <div class="modal-actions"><button class="btn secondary" data-action="modal-close">Annulla</button><button class="btn ${permanent ? "danger" : ""}" data-action="clean-confirm" data-scope="${scope}" data-mode="${permanent ? "permanent" : "trash"}">${esc(permanent ? "Elimina definitivamente" : "Sposta nel Cestino")}</button></div>`);
  }

  function openUninstallModal(id) {
    const app = (S.snap.apps || []).find((a) => a.id === id);
    if (!app) return;
    const leftovers = app.leftovers || [];
    openModal(`<h3>Disinstalla ${esc(app.name)}</h3>
      <p>L'app (${bytes(app.size)}) verrà spostata nel Cestino. Puoi ripristinarla da Finder.</p>
      ${leftovers.length ? `<label class="modal-check"><input type="checkbox" id="uninstall-leftovers" checked><span><b>Rimuovi anche i residui</b><span>${leftovers.length} elementi · ${bytes(app.leftoversSize)}</span></span></label>` : ""}
      ${leftovers.length ? `<div class="modal-list">${leftovers.map((l) => `<div class="row"><span class="file-ico amber">${ICON("folder")}</span><span class="row-main"><span class="row-name"><span class="name">${esc(l.name)}</span></span><span class="row-detail">${esc(l.path)}</span></span><span class="row-size">${bytes(l.size)}</span></div>`).join("")}</div>` : ""}
      ${leftovers.length ? `<p class="summary-sub">Mostro i residui associati in modo univoco nei percorsi standard; i componenti condivisi con altre app vengono lasciati intatti.</p>` : ""}
      ${app.path?.startsWith("/Applications/") || leftovers.some((item) => item.path?.startsWith("/Library/")) ? `<div class="banner amber">macOS può chiedere la password amministratore per spostare app o residui di sistema nel Cestino. L'autorizzazione riguarda solo gli elementi selezionati e la password non viene salvata.</div>` : ""}
      <div class="modal-actions"><button class="btn secondary" data-action="modal-close">Annulla</button><button class="btn danger" data-action="uninstall-confirm" data-id="${esc(app.id)}">Disinstalla</button></div>`);
  }

  function openConfirm(title, message, label, destructive, action, payload) {
    S.pending = { action, payload };
    openModal(`<h3>${esc(title)}</h3><p>${esc(message)}</p>
      ${destructive ? `<div class="modal-warning">${ICON("warning")}<div>Questa operazione non può essere annullata.</div></div>` : ""}
      <div class="modal-actions"><button class="btn secondary" data-action="modal-close">Annulla</button><button class="btn ${destructive ? "danger" : ""}" data-action="pending-confirm">${esc(label)}</button></div>`);
  }

  function openAbout() {
    openModal(`<div style="text-align:center"><div style="display:flex;justify-content:center;margin-bottom:14px"><span class="brand-mark" style="width:78px;height:78px;border-radius:22px">${ICON("sparkles")}</span></div>
      <h3>CleanMyDevice</h3><p style="margin-top:4px">Versione ${esc(S.snap?.version || "1.0")} · build locale</p></div>
      <p style="text-align:center">Pulizia, protezione, spazio e recupero dati in un'unica app per Mac, Android e iPhone. Progetto indipendente, senza telemetria e senza rete.</p>
      <div class="modal-list" style="margin-top:14px">
        <div class="dotline">${ICON("check")} Nessun codice o asset di CleanMyMac / Disk Drill</div>
        <div class="dotline">${ICON("check")} Pulizia con Cestino e conferma esplicita</div>
        <div class="dotline">${ICON("check")} Quarantena locale, log locale, nessun cloud</div>
        <div class="dotline">${ICON("check")} Recupero su immagini e cartelle in sola lettura</div>
      </div>
      <div class="modal-actions"><button class="btn" data-action="modal-close">Chiudi</button></div>`);
  }

  function showToast(text, style = "info") {
    const layer = $("#toast-layer");
    const el = document.createElement("div");
    el.className = `toast ${style}`;
    const iconName = style === "success" ? "check" : style === "error" ? "x" : style === "warning" ? "warning" : "info";
    el.innerHTML = `${ICON(iconName)}<span>${esc(localized(text))}</span>`;
    layer.appendChild(el);
    setTimeout(() => {
      el.style.transition = "opacity .25s ease, transform .25s ease";
      el.style.opacity = "0";
      el.style.transform = "translateY(8px)";
      setTimeout(() => el.remove(), 260);
    }, 3400);
  }

  // ------------------------------------------------------------------
  // Progress update (senza ridisegnare la pagina)
  // ------------------------------------------------------------------

  function updateProgressUI() {
    document.body.classList.toggle("scanning", S.scanning);
    const smart = document.querySelector(".smart-label");
    if (smart) smart.textContent = S.scanning ? `Scansione ${pct(S.progress)}` : "Smart Scan";
    const ring = $("#hero-ring-progress");
    if (ring) {
      const c = 2 * Math.PI * 100;
      const value = S.scanning ? S.progress : (S.snap?.lastScan ? 1 : 0.94);
      ring.style.strokeDashoffset = String(c * (1 - Math.max(0.015, Math.min(1, value))));
    }
    const valueEl = $("#ring-value");
    if (valueEl && S.scanning) valueEl.textContent = pct(S.progress);
    const labelEl = $("#ring-label");
    if (labelEl && S.scanning) labelEl.textContent = S.status || "Scansione in corso";
    const live = $("#scan-live-text");
    if (live) live.textContent = localized(S.status || "In corso");
    const bar = $("#scan-bar");
    if (bar) bar.style.width = `${S.progress * 100}%`;
    const percent = $("#scan-percent");
    if (percent) percent.textContent = pct(S.progress);
    const status = $("#scan-status");
    if (status) status.textContent = localized(S.status || "Scansione in corso");
  }

  // ------------------------------------------------------------------
  // Eventi
  // ------------------------------------------------------------------

  document.addEventListener("click", (event) => {
    if (event.target.classList.contains("modal-backdrop")) { closeModal(); return; }
    const el = event.target.closest("[data-action]");
    if (!el) return;
    const action = el.dataset.action;

    if (action === "nav") { nav(el.dataset.route); return; }
    if (action === "du-refresh") { send("disk-utility-refresh"); return; }
    if (action === "du-mode") { S.diskUtility.mode = el.dataset.mode; S.diskUtility.confirm = null; S.diskUtility.typed = ""; render(); return; }
    if (action === "du-cancel") { S.diskUtility.confirm = null; S.diskUtility.typed = ""; render(); return; }
    if (action === "du-review") {
      const value = (key) => document.querySelector(`[data-input="${key}"]`)?.value || "";
      const targetSelect = document.querySelector('[data-input="du-disk"]');
      const device = targetSelect?.value || "";
      const identity = targetSelect?.selectedOptions?.[0]?.dataset.identity ? dec(targetSelect.selectedOptions[0].dataset.identity) : "";
      const target = (S.snap?.diskUtilityDisks || []).find((d) => d.device === device);
      if (!target || target.isRunningDisk || !identity) { showToast("Scegli un disco esterno disponibile", "warning"); return; }
      let command, payload;
      if (S.diskUtility.mode === "format") {
        command = "disk-utility-format";
        payload = { device, identity, filesystem: value("du-format"), name: value("du-name").trim(), scheme: value("du-scheme") };
      } else {
        const count = Number(value("du-partition-count")) || 2;
        const partitions = Array.from({ length: count }, (_, i) => ({
          name: value(`du-part-${i + 1}-name`).trim(),
          filesystem: value(`du-part-${i + 1}-format`),
          size: value(`du-part-${i + 1}-size`).trim().toUpperCase()
        }));
        command = "disk-utility-partition";
        payload = { device, identity, scheme: value("du-scheme"), partitions };
      }
      const details = command === "disk-utility-format"
        ? `Volume “${payload.name}” · ${payload.filesystem} · ${payload.scheme}`
        : `${payload.partitions.length} partizioni · ${payload.partitions.map((p) => `${p.name} (${p.filesystem}, ${p.size})`).join(" · ")} · ${payload.scheme}`;
      S.diskUtility.device = device;
      S.diskUtility.confirm = { command, payload, device, name: target.name, details };
      S.diskUtility.typed = "";
      render();
      return;
    }
    if (action === "du-confirm") {
      const confirmation = S.diskUtility.confirm;
      if (!confirmation || S.diskUtility.typed !== confirmation.device || S.snap?.diskUtilityBusy) return;
      send(confirmation.command, confirmation.payload);
      S.diskUtility.confirm = null;
      S.diskUtility.typed = "";
      render();
      return;
    }
    if (action === "scan") { send("scan", { module: el.dataset.module }); return; }
    if (action === "file-search-pick") { send("pick-file-search-root"); return; }
    if (action === "file-search-run") {
      S.fileSearch.limit = 200;
      S.fileSearch.dirty = false;
      send("search-files", {
        root: S.snap?.fileSearchRoot || S.snap?.homePath,
        name: S.fileSearch.name,
        nameMatch: S.fileSearch.nameMatch,
        fileType: S.fileSearch.fileType,
        sizeTarget: S.fileSearch.sizeTarget,
        includeHidden: S.fileSearch.includeHidden,
        asAdmin: S.fileSearch.asAdmin
      });
      return;
    }
    if (action === "file-search-size") { S.fileSearch.sizeTarget = el.dataset.value; S.fileSearch.dirty = true; render(); return; }
    if (action === "file-search-more") { S.fileSearch.limit += 200; render(); return; }
    if (action === "cancel") { send("cancel"); return; }
    if (action === "toggle") { toggleRow(el.dataset.scope, decodeURIComponent(el.dataset.id)); return; }
    if (action === "select-all") { selectAll(el.dataset.scope, el.dataset.value === "true"); return; }
    if (action === "select-safe") { selectSafe(el.dataset.scope); return; }
    if (action === "group-select") {
      const scope = el.dataset.scope;
      const groupId = el.dataset.group;
      const items = scope === "junk"
        ? (S.snap.junk?.groups || []).find((g) => String(g.id) === groupId)?.items || []
        : scope === "privacy"
          ? (S.snap.privacy || []).filter((x) => x.category === groupId)
          : scope === "large"
            ? (S.snap.large || [])
          : scope === "duplicates"
            ? (S.snap.duplicates || []).find((g) => String(g.id) === groupId)?.files.filter((f) => f.path !== (S.snap.duplicates || []).find((x) => String(x.id) === groupId)?.keep && f.advice?.verdict === "recommended").map((f) => ({ id: f.path })) || []
            : [];
      const selectable = items.filter((x) => x.selectable !== false);
      const all = selectable.length > 0 && (scope === "duplicates"
        ? selectable.some((x) => S.selected[scope].has(x.id))
        : selectable.every((x) => S.selected[scope].has(x.id)));
      selectable.forEach((x) => all ? S.selected[scope].delete(x.id) : S.selected[scope].add(x.id));
      render();
      return;
    }
    if (action === "expand") {
      const id = el.dataset.group;
      if (S.expanded.has(id)) S.expanded.delete(id); else S.expanded.add(id);
      render();
      return;
    }
    if (action === "clean-open") { openCleanModal(el.dataset.scope, el.dataset.mode || "trash"); return; }
    if (action === "smart-results") {
      document.querySelector("#smart-results")?.scrollIntoView({ behavior: "smooth", block: "start" });
      return;
    }
    if (action === "clean-confirm") {
      const scope = el.dataset.scope;
      const mode = el.dataset.mode || "trash";
      const info = selectedInfo(scope);
      closeModal();
      if (info.count) send("clean", { scope, ids: info.items.map((x) => x.id), mode });
      return;
    }
    if (action === "uninstall-open") { openUninstallModal(el.dataset.id); return; }
    if (action === "uninstall-confirm") {
      const id = el.dataset.id;
      const checkbox = $("#uninstall-leftovers");
      const include = checkbox ? checkbox.checked : true;
      closeModal();
      send("uninstall", { appID: id, includeLeftovers: include });
      return;
    }
    if (action === "quarantine-all") {
      const ids = (S.snap.malware?.findings || []).filter((f) => f.canQuarantine).map((f) => f.id);
      if (!ids.length) { showToast("Nessun elemento in quarantena disponibile", "info"); return; }
      openConfirm("Mettere in quarantena?", `${ids.length} elementi sospetti verranno spostati in una cartella di quarantena locale. Non verranno eseguiti.`, "Metti in quarantena", false, "quarantine", { ids });
      return;
    }
    if (action === "quarantine-one") {
      openConfirm("Mettere in quarantena?", "L'elemento verrà spostato nella quarantena locale di CleanMyDevice.", "Metti in quarantena", false, "quarantine", { ids: [el.dataset.id] });
      return;
    }
    if (action === "phone-refresh") { send("phone-refresh"); return; }
    if (action === "phone-backup") { send("phone-backup", { deviceID: el.dataset.id }); return; }
    if (action === "phone-trim") { openConfirm("Ripulire la cache di Android?", "Android chiederà al sistema di liberare la cache delle app. Non vengono toccati foto, messaggi o documenti.", "Ripulisci cache", false, "phone-trim", { deviceID: el.dataset.id }); return; }
    if (action === "backup-delete") { openConfirm("Eliminare il backup?", "Il backup locale verrà spostato nel Cestino. Potrai ripristinarlo da Finder.", "Sposta nel Cestino", false, "backup-delete", { path: decodeURIComponent(el.dataset.path) }); return; }
    if (action === "lens-open") { S.selected.spacelens.clear(); send("spacelens-open", { path: dec(el.dataset.path) }); return; }
    if (action === "lens-root") { S.selected.spacelens.clear(); send("spacelens-root", { path: dec(el.dataset.path) }); return; }
    if (action === "lens-pick") { send("spacelens-pick"); return; }
    if (action === "perf-verdict") { S.perf.verdict = el.dataset.verdict; render(); return; }
    if (action === "perf-refresh") { send("perf-refresh"); return; }
    if (action === "perf-toggle") { send("perf-toggle", { id: el.dataset.id, enabled: el.dataset.enabled === "true" }); return; }
    if (action === "perf-trash") { openConfirm("Rimuovere l'elemento di avvio?", "Il file di configurazione verrà spostato nel Cestino e non partirà più all'accesso.", "Sposta nel Cestino", false, "perf-trash", { id: el.dataset.id }); return; }
    if (action === "perf-quit") { send("perf-quit", { pid: Number(el.dataset.pid) }); return; }
    if (action === "process-monitor-refresh") { send("process-monitor-refresh"); return; }
    if (action === "process-monitor-more") { S.processMonitor.limit += 100; updateProcessMonitorView(); return; }
    if (action === "process-monitor-sort") {
      const key = el.dataset.sortKey;
      if (!key) return;
      if (S.processMonitor.sort === key) {
        S.processMonitor.sortDirection = S.processMonitor.sortDirection === "asc" ? "desc" : "asc";
      } else {
        S.processMonitor.sort = key;
        S.processMonitor.sortDirection = ["name", "pid", "parentPID", "user", "state", "elapsed"].includes(key) ? "asc" : "desc";
      }
      updateProcessMonitorView();
      return;
    }
    if (action === "process-monitor-terminate") {
      const pid = Number(el.dataset.pid);
      const process = S.processMonitor.rows.find((item) => Number(item.pid) === pid);
      if (!process?.canTerminate) return;
      openConfirm(
        "Terminare questo processo?",
        `${process.name} (PID ${process.pid}) riceverà una richiesta di chiusura. Il programma potrebbe perdere dati non salvati.`,
        "Termina processo",
        true,
        "process-monitor-terminate",
        { pid: process.pid, path: process.path }
      );
      return;
    }
    if (action === "perf-task") { send("perf-task", { id: el.dataset.id }); return; }
    if (action === "open-login-items") { send("open-url", { url: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension" }); return; }
    if (action === "dup-verdict") { S.dup.verdict = el.dataset.verdict; S.dup.limit = 80; render(); return; }
    if (action === "dup-preview-close") { closeModal(); return; }
    if (action === "dup-preview") {
      const group = (S.snap?.duplicates || []).find((g) => g.id === el.dataset.group);
      if (!group) return;
      S.duplicatePreview = { groupID: group.id, total: group.files.length, loading: true, previews: [] };
      openModal(renderDuplicatePreviewModal(), true);
      send("duplicate-preview", { groupID: group.id });
      return;
    }
    if (action === "large-verdict") { S.large.verdict = el.dataset.verdict; render(); return; }
    if (action === "large-age") { send("set-large-options", { minSizeMB: Math.round(Number(S.snap.largeMinSize || 100_000_000) / 1_000_000), olderThanDays: Number(el.dataset.days) || 0 }); return; }
    if (action === "large-select-recommended") {
      const rec = (S.snap.large || []).filter((x) => x.advice?.verdict === "recommended").map((x) => x.id);
      const allOn = rec.length && rec.every((id) => S.selected.large.has(id));
      rec.forEach((id) => allOn ? S.selected.large.delete(id) : S.selected.large.add(id));
      if (!rec.length) showToast("Nessun file consigliato da rimuovere", "info");
      render();
      return;
    }
    if (action === "dup-cat") { S.dup.cat = el.dataset.cat; S.dup.limit = 80; render(); return; }
    if (action === "dup-vol") { S.dup.vol = el.dataset.vol; S.dup.limit = 80; render(); return; }
    if (action === "dup-more") { S.dup.limit += 80; render(); return; }
    if (action === "dup-min") { send("set-duplicate-options", { minSize: Number(el.dataset.size) }); return; }
    if (action === "dup-vol-all") { send("set-duplicate-options", { volumes: [] }); return; }
    if (action === "dup-vol-toggle") {
      const all = (S.snap.volumes || []).map((v) => v.mountPoint);
      const current = new Set(S.snap.duplicateVolumes || []);
      const mp = el.dataset.mount;
      if (current.has(mp)) current.delete(mp); else current.add(mp);
      const list = [...current];
      send("set-duplicate-options", { volumes: list.length === all.length ? [] : list });
      return;
    }
    if (action === "dup-select-visible") {
      const visible = duplicateVisible().slice(0, S.dup.limit);
      const copies = visible.flatMap((g) => (g.files || []).filter((f) => f.path !== g.keep && f.advice?.verdict === "recommended").map((f) => f.path));
      if (!copies.length) { showToast("Nessuna copia consigliata tra quelle visibili", "info"); return; }
      const allOn = copies.length && copies.every((p) => S.selected.duplicates.has(p));
      copies.forEach((p) => allOn ? S.selected.duplicates.delete(p) : S.selected.duplicates.add(p));
      render();
      return;
    }
    if (action === "rec-mode") { S.selected.recovery.clear(); send("set-recovery-mode", { mode: el.dataset.mode }); return; }
    if (action === "rec-cat") {
      const c = el.dataset.cat;
      if (c === "all") S.rec.cats.clear(); else if (S.rec.cats.has(c)) S.rec.cats.delete(c); else S.rec.cats.add(c);
      S.rec.limit = 200; pruneRecoverySelection(); render(); return;
    }
    if (action === "rec-period") { S.rec.period = el.dataset.period; S.rec.limit = 200; pruneRecoverySelection(); render(); return; }
    if (action === "rec-more") { S.rec.limit += 200; render(); return; }
    if (action === "rec-select-visible") {
      const visible = recoveryVisible();
      const allOn = visible.length && visible.every((c) => S.selected.recovery.has(c.id));
      visible.forEach((c) => allOn ? S.selected.recovery.delete(c.id) : S.selected.recovery.add(c.id));
      render();
      return;
    }
    if (action === "recovery-restore-original") {
      const info = selectedInfo("recovery");
      if (!info.count) return;
      send("recovery-restore-original", { ids: info.items.map((x) => x.id) });
      S.selected.recovery.clear();
      return;
    }
    if (action === "pick-source") { send("pick-recovery-source", { kind: el.dataset.kind || "folder" }); return; }
    if (action === "refresh-recovery-targets") { send("refresh-recovery-targets"); return; }
    if (action === "set-depth") { send("set-recovery-depth", { deep: el.dataset.deep === "true" }); return; }
    if (action === "recovery-scan") { send("recovery-scan", { deep: S.snap?.recoveryDeep || false }); return; }
    if (action === "pick-dest") { send("pick-recovery-destination"); return; }
    if (action === "recovery-recover") {
      const info = selectedInfo("recovery");
      if (!info.count) { showToast("Seleziona i file da recuperare", "info"); return; }
      if (!S.snap?.recoveryDestination) { send("pick-recovery-destination"); showToast("Scegli la cartella di destinazione, poi premi di nuovo Recupera", "info"); return; }
      send("recovery-recover", { ids: info.items.map((x) => x.id) });
      return;
    }
    if (action === "empty-trash") { openConfirm("Svuotare il Cestino?", "Il contenuto del Cestino verrà eliminato definitivamente. Questa azione non può essere annullata.", "Svuota Cestino", true, "empty-trash", {}); return; }
    if (action === "open-fda") { send("open-fda"); return; }
    if (action === "relaunch") { send("relaunch"); return; }
    if (action === "open-quarantine") { send("open-quarantine"); return; }
    if (action === "open-log") { send("open-log"); return; }
    if (action === "open-disk") { send("open-disk-utility"); return; }
    if (action === "permission-check") { send("permission-check"); return; }
    if (action === "refresh-volumes") { send("refresh-volumes"); return; }
    if (action === "about") { openAbout(); return; }
    if (action === "add-exclusion") { send("add-exclusion"); return; }
    if (action === "remove-exclusion") { send("remove-exclusion", { path: decodeURIComponent(el.dataset.path) }); return; }
    if (action === "restore-quarantine") { send("restore-quarantine", { path: decodeURIComponent(el.dataset.path) }); return; }
    if (action === "show-onboarding") { S.onboardingShown = true; openOnboarding(); return; }
    if (action === "onboarding-complete") { send("onboarding-complete"); closeModal(); return; }
    if (action === "app-sort") { S.appSort = S.appSort === "size" ? "name" : "size"; render(); return; }
    if (action === "reveal") { send("reveal", { path: decodeURIComponent(el.dataset.path) }); return; }
    if (action === "modal-close" || action === "modal-backdrop") { closeModal(); return; }
    if (action === "pending-confirm") {
      const pending = S.pending;
      closeModal();
      if (pending) send(pending.action, pending.payload);
      return;
    }
  });

  document.addEventListener("input", (event) => {
    if (event.target.id === "app-search") {
      S.appSearch = event.target.value;
      const grid = $("#apps-grid");
      if (grid) grid.innerHTML = appsGridHTML();
      const count = $("#apps-count");
      if (count) count.textContent = `${filteredApps().length} app`;
    }
    const key = event.target.dataset?.input;
    if (key === "du-confirm-id") {
      S.diskUtility.typed = event.target.value;
      const button = document.querySelector('[data-action="du-confirm"]');
      if (button) button.disabled = S.diskUtility.typed !== S.diskUtility.confirm?.device || !!S.snap?.diskUtilityBusy;
    } else if (key === "file-search-name") {
      S.fileSearch.name = event.target.value;
      S.fileSearch.dirty = true;
      const note = $("#file-search-dirty-note");
      if (note && S.snap?.fileSearchHasSearched) note.hidden = false;
    } else if (key === "process-monitor-search") {
      S.processMonitor.query = event.target.value;
      S.processMonitor.limit = 100;
      updateProcessMonitorView();
    } else if (key === "rec-q" || key === "rec-from" || key === "rec-to") {
      const field = { "rec-q": "q", "rec-from": "from", "rec-to": "to" }[key];
      S.rec[field] = event.target.value;
      clearTimeout(S.recTimer);
      S.recTimer = setTimeout(() => {
        const caret = event.target.selectionStart;
        S.rec.limit = 200;
        pruneRecoverySelection();
        render();
        const again = document.querySelector(`[data-input="${key}"]`);
        if (again) {
          again.focus();
          if (key === "rec-q" && caret != null) again.setSelectionRange(caret, caret);
        }
      }, key === "rec-q" ? 180 : 0);
    } else if (key === "large-threshold") {
      const value = Number(event.target.value) || 100;
      const label = document.querySelector("#large-threshold-value");
      if (label) label.textContent = value >= 1000 ? `${num.format(value / 1000)} GB` : `${value} MB`;
    }
  });

  document.addEventListener("change", (event) => {
    const key = event.target.dataset?.input;
    if (key === "recovery-target") {
      S.selected.recovery.clear();
      send("set-recovery-target", { device: event.target.value });
    } else if (key === "du-disk") {
      S.diskUtility.device = event.target.value;
    } else if (key === "du-partition-count") {
      S.diskUtility.partitionCount = Number(event.target.value) || 2;
      render();
    } else if (event.target.id === "app-language") {
      send("set-language", { language: event.target.value });
    } else if (key === "file-search-match") {
      S.fileSearch.nameMatch = event.target.value;
      S.fileSearch.dirty = true;
    } else if (key === "file-search-type") {
      S.fileSearch.fileType = event.target.value;
      S.fileSearch.dirty = true;
    } else if (key === "file-search-hidden") {
      S.fileSearch.includeHidden = event.target.checked;
      S.fileSearch.dirty = true;
    } else if (key === "file-search-admin") {
      S.fileSearch.asAdmin = event.target.checked;
      S.fileSearch.dirty = true;
    } else if (key === "process-monitor-scope") {
      S.processMonitor.scope = event.target.value;
      S.processMonitor.limit = 100;
      updateProcessMonitorView();
    } else if (key === "large-threshold") {
      send("set-large-options", {
        minSizeMB: Number(event.target.value) || 100,
        olderThanDays: Number(S.snap?.largeOlderThanDays) || 0
      });
    }
    if (key?.startsWith("file-search-") && S.snap?.fileSearchHasSearched) {
      const note = $("#file-search-dirty-note");
      if (note) note.hidden = false;
    }
  });

  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape") closeModal();
    if (event.key === "Enter" && event.target?.dataset?.input === "file-search-name") {
      event.preventDefault();
      $(`[data-action="file-search-run"]`)?.click();
    }
  });

  window.addEventListener("focus", () => {
    if (S.snap && !S.snap.permission) setTimeout(() => send("permission-check"), 250);
  });
  document.addEventListener("visibilitychange", () => {
    if (!document.hidden && S.snap && !S.snap.permission) setTimeout(() => send("permission-check"), 250);
  });
  setInterval(() => {
    if (!document.hidden && S.route === "processMonitor") send("process-monitor-refresh");
  }, 5000);

  // ------------------------------------------------------------------
  // Modalità demo (solo browser, non WKWebView)
  // ------------------------------------------------------------------

  function demoSnapshot() {
    const now = new Date();
    const iso = now.toISOString();
    const item = (id, name, size, category, detail, risk = 1, permanent = false, kind = "file") => ({
      id, name, size, path: `/Users/demo/${name}`, category, detail,
      risk: risk === 0 ? "Sicuro" : risk === 1 ? "Da rivedere" : "Protetto",
      riskLevel: risk, kind, permanent, selectable: risk !== 2
    });
    const cache = [
      item("j1", "com.apple.Safari", 1_420_000_000, "Cache utente", "Cache rigenerabile", 0, false, "cache"),
      item("j2", "com.spotify.client", 820_000_000, "Cache utente", "Cache rigenerabile", 0, false, "cache"),
      item("j3", "com.apple.dt.Xcode", 2_100_000_000, "Cache utente", "Cache rigenerabile", 0, false, "cache"),
      item("j4", "Homebrew", 460_000_000, "Cache utente", "Cache rigenerabile", 0, false, "cache"),
      item("j5", "com.tinyspeck.slackmacgap", 310_000_000, "Cache utente", "Cache rigenerabile", 0, false, "cache")
    ];
    const logs = [
      item("j6", "DiagnosticReports", 240_000_000, "Log di sistema", "Report diagnostici", 0, false, "log"),
      item("j7", "system.log", 18_000_000, "Log di sistema", "Log locale", 0, false, "log")
    ];
    const trash = [
      item("j8", "old-project.zip", 1_800_000_000, "Cestino", "Eliminazione definitiva al momento della pulizia", 1, true, "trash"),
      item("j9", "installer.dmg", 640_000_000, "Cestino", "Eliminazione definitiva al momento della pulizia", 1, true, "trash")
    ];
    const derived = [
      item("j10", "ModuleCache.noindex", 3_200_000_000, "Xcode DerivedData", "Indici di build Xcode", 0, false, "cache"),
      item("j11", "Build", 1_100_000_000, "Xcode DerivedData", "Build temporanee Xcode", 0, false, "cache")
    ];
    const backups = [
      item("j12", "00008110-001A2C3D4E5F6G7H", 12_400_000_000, "Backup iOS locali", "Backup iPhone di Luigi · 12 ottobre", 1, false, "backup")
    ];
    const groups = [
      { id: "Cache utente", title: "Cache utente", symbol: "drive", accent: "violet", explanation: "File temporanei che le app ricreano quando servono.", items: cache },
      { id: "Log di sistema", title: "Log di sistema", symbol: "doc", accent: "cyan", explanation: "Registri e report diagnostici della tua utenza.", items: logs },
      { id: "Cestino", title: "Cestino", symbol: "trash", accent: "pink", explanation: "Gli elementi nel Cestino occupano spazio finché non lo svuoti.", items: trash },
      { id: "Xcode DerivedData", title: "Xcode DerivedData", symbol: "gear", accent: "amber", explanation: "Indici e build temporanee di Xcode, rigenerabili.", items: derived },
      { id: "Backup iOS locali", title: "Backup iOS locali", symbol: "drive", accent: "amber", explanation: "Backup dei tuoi dispositivi salvati sul Mac: verifica prima di eliminarli.", items: backups }
    ];
    const allJunk = groups.flatMap((g) => g.items);
    const total = allJunk.reduce((a, x) => a + x.size, 0);
    const safeSize = allJunk.filter((x) => x.riskLevel === 0).reduce((a, x) => a + x.size, 0);

    const large = [
      item("l1", "Final Cut Library.fcpbundle", 42_000_000_000, "File grandi", "12 settembre · Movies", 1, false, "file"),
      item("l2", "vacanze-2025.mov", 8_400_000_000, "File grandi", "3 agosto · Movies", 1, false, "file"),
      item("l3", "Xcode_26_beta.xip", 6_200_000_000, "File grandi", "28 agosto · Downloads", 1, false, "file"),
      item("l4", "backup-progetto.zip", 3_100_000_000, "File grandi", "1 ottobre · Documents", 1, false, "file")
    ];

    const duplicates = [
      {
        id: "d1", hash: "9f2c41ab77e1c0d3", size: 2_400_000_000, wasted: 4_800_000_000, keep: "/Users/demo/Pictures/IMG_4821.jpg",
        files: [
          { path: "/Users/demo/Pictures/IMG_4821.jpg", name: "IMG_4821.jpg", size: 2_400_000_000 },
          { path: "/Users/demo/Downloads/IMG_4821 copia.jpg", name: "IMG_4821 copia.jpg", size: 2_400_000_000 },
          { path: "/Users/demo/Desktop/IMG_4821 (1).jpg", name: "IMG_4821 (1).jpg", size: 2_400_000_000 }
        ]
      },
      {
        id: "d2", hash: "aa71bd3cc9187e42", size: 640_000_000, wasted: 1_280_000_000, keep: "/Users/demo/Documents/preventivo.pdf",
        files: [
          { path: "/Users/demo/Documents/preventivo.pdf", name: "preventivo.pdf", size: 640_000_000 },
          { path: "/Users/demo/Downloads/preventivo.pdf", name: "preventivo.pdf", size: 640_000_000 }
        ]
      }
    ];

    const apps = [
      { id: "a1", name: "Xcode", bundleID: "com.apple.dt.Xcode", version: "26.0", path: "/Applications/Xcode.app", size: 18_400_000_000, lastUsed: iso, isSystem: true, leftovers: [], leftoversSize: 0 },
      { id: "a2", name: "Final Cut Pro", bundleID: "com.apple.FinalCut", version: "11.1", path: "/Applications/Final Cut Pro.app", size: 9_200_000_000, lastUsed: iso, isSystem: true, leftovers: [], leftoversSize: 0 },
      { id: "a3", name: "Slack", bundleID: "com.tinyspeck.slackmacgap", version: "4.45", path: "/Applications/Slack.app", size: 1_240_000_000, lastUsed: iso, isSystem: false, leftovers: [item("r1", "com.tinyspeck.slackmacgap", 820_000_000, "Residui app", "~/Library/Application Support", 1, false, "folder")], leftoversSize: 820_000_000 },
      { id: "a4", name: "Spotify", bundleID: "com.spotify.client", version: "1.2.60", path: "/Applications/Spotify.app", size: 410_000_000, lastUsed: iso, isSystem: false, leftovers: [item("r2", "com.spotify.client", 310_000_000, "Residui app", "~/Library/Caches", 0, false, "cache")], leftoversSize: 310_000_000 },
      { id: "a5", name: "Figma", bundleID: "com.figma.Desktop", version: "125.4", path: "/Applications/Figma.app", size: 380_000_000, lastUsed: iso, isSystem: false, leftovers: [], leftoversSize: 0 },
      { id: "a6", name: "Visual Studio Code", bundleID: "com.microsoft.VSCode", version: "1.105", path: "/Applications/Visual Studio Code.app", size: 620_000_000, lastUsed: iso, isSystem: false, leftovers: [], leftoversSize: 0 }
    ];

    const privacy = [
      item("p1", "com.apple.Safari", 1_420_000_000, "Safari", "Cache del browser", 0, false, "cache"),
      item("p2", "History.db", 84_000_000, "Safari", "Cronologia e attività Safari · operazione non reversibile", 1, false, "browserData"),
      item("p3", "Cache", 920_000_000, "Google Chrome", "Cache del profilo Default", 0, false, "cache"),
      item("p4", "Cookies", 12_000_000, "Google Chrome", "Cookie e dati del profilo Default · potresti dover riaccedere ai siti", 1, false, "browserData"),
      item("p5", "cache2", 310_000_000, "Firefox", "Cache del profilo x7f2.default", 0, false, "cache"),
      item("p6", "com.apple.sharedfilelist", 4_000_000, "Recenti di macOS", "Elenchi dei file e delle app recenti", 1, false, "browserData")
    ];

    const phone = {
      adb: true, libimobiledevice: false,
      notes: ["Trovati 1 backup iOS locali sul Mac."],
      devices: [{
        id: "android-1", platform: "android", name: "Samsung Galaxy S24", model: "SM_S921B", osVersion: "Android 15", serial: "R5CX30XXXXX", connection: "connected", connectionLabel: "Collegato",
        storageTotal: 137_438_953_472, storageFree: 43_980_000_000, storageUsed: 93_458_953_472, usedRatio: 0.68,
        note: "Debug USB autorizzato. Backup e pulizia solo su selezione.",
        folders: [
          { name: "DCIM", path: "/sdcard/DCIM", size: 28_400_000_000 },
          { name: "Pictures", path: "/sdcard/Pictures", size: 9_200_000_000 },
          { name: "Download", path: "/sdcard/Download", size: 6_400_000_000 },
          { name: "Movies", path: "/sdcard/Movies", size: 4_100_000_000 },
          { name: "WhatsApp", path: "/sdcard/WhatsApp/Media", size: 12_800_000_000 },
          { name: "Android/data", path: "/sdcard/Android/data", size: 8_300_000_000 }
        ]
      }],
      backups: [{ id: "b1", path: "/Users/demo/Library/Application Support/MobileSync/Backup/00008110", deviceName: "iPhone di Luigi", productType: "iPhone17,1", osVersion: "26.1", lastBackup: iso, size: 12_400_000_000 }]
    };

    const day = 86400000;
    const rc = (id, name, ext, category, categoryTitle, ago, size, orig) => ({
      id, name, ext, category, categoryTitle, origin: "trash", originTitle: "Cestino", date: new Date(Date.now() - ago * day).toISOString(),
      originalPath: orig, size, confidence: 1, note: "Nel Cestino di Macintosh HD", source: "/Users/demo/.Trash/" + name, kind: "other", kindTitle: "File", offset: 0
    });
    const recovery = {
      source: "/Users/demo/.Trash", mode: "trash", isImage: false, scannedBytes: 0, duration: 0.4, errors: [],
      candidates: [
        rc("rc1", "Vacanze_Sardegna_041.HEIC", "heic", "images", "Immagini", 0.3, 3_400_000, "/Users/demo/Pictures/Vacanze/Vacanze_Sardegna_041.HEIC"),
        rc("rc2", "Contratto affitto 2026.pdf", "pdf", "documents", "Documenti", 2, 640_000, "/Users/demo/Documents/Casa/Contratto affitto 2026.pdf"),
        rc("rc3", "Matrimonio_Giulia.mov", "mov", "videos", "Video", 6, 1_800_000_000, "/Users/demo/Movies/Matrimonio_Giulia.mov"),
        rc("rc4", "Preventivo_cucina.xlsx", "xlsx", "documents", "Documenti", 12, 84_000, "/Users/demo/Downloads/Preventivo_cucina.xlsx"),
        rc("rc5", "Nota vocale 12.m4a", "m4a", "audio", "Audio", 20, 2_100_000, null),
        rc("rc6", "Foto_scansionate.zip", "zip", "archives", "Archivi", 45, 96_000_000, "/Users/demo/Desktop/Foto_scansionate.zip")
      ]
    };
    recovery.scannedBytes = recovery.candidates.reduce((a, c) => a + c.size, 0);

    const volume = { id: "v1", name: "Macintosh HD", mountPoint: "/", device: "disk3s1", fileSystem: "APFS", total: 994_662_584_320, free: 436_200_000_000, used: 558_462_584_320, purgeable: 12_800_000_000, smartStatus: "Verified", fileVault: true, solidState: true, isInternal: true, isBoot: true, isReadOnly: false, healthScore: 98, healthLabel: "Ottima", usedRatio: 0.56 };

    return {
      permission: true, onboardingSeen: true,
      exclusions: ["/Users/demo/Movies/Archivio"],
      quarantine: [{ name: "com.adware.searchbar.plist", originalPath: "/Users/demo/Library/LaunchAgents/com.adware.searchbar.plist", quarantinedPath: "/Users/demo/Library/Application Support/CleanMyDevice/Quarantine/com.adware.searchbar-1a2b3c.plist", date: iso, size: 4_800 }],
      userName: "Luigi Ferri", scanning: false, cleaning: false, phoneBusy: false,
      activeModule: null, progress: 0, status: "Completato", version: "1.0.0",
      lastScan: iso, lastReport: { removed: 42, freed: 8_400_000_000, failed: 0, permanent: false, summary: "42 elementi · 8,4 GB liberati" },
      volumes: [volume], junk: { total, itemCount: allJunk.length, safeSize, groups },
      large, duplicates, apps, privacy,
      malware: { scanned: 312, duration: 1.4, findings: [{ id: "m1", name: "com.adware.searchbar", path: "/Users/demo/Library/LaunchAgents/com.adware.searchbar.plist", reason: "Agente di avvio sospetto: corrisponde a “adware”", severity: "Media", severityLevel: 1, canQuarantine: true }] },
      phone, recovery, recoverySource: null, recoveryMode: "trash", recoveryDestination: "/Volumes/Backup/Recuperati", recoveryDeep: false, duplicateMinSize: 1000000, duplicateVolumes: null,
      logPath: "/Users/demo/Library/Logs/CleanMyDevice.log", quarantinePath: "/Users/demo/Library/Application Support/CleanMyDevice/Quarantine"
    };
  }

  // ------------------------------------------------------------------
  // Avvio
  // ------------------------------------------------------------------

  const isDemo = !window.webkit?.messageHandlers?.app;
  if (isDemo) {
    S.snap = demoSnapshot();
    const params = new URLSearchParams(location.search);
    S.route = params.get("route") || "dashboard";
    S.lastScanSeen = S.snap.lastScan || "demo";
    resetSelections();
    render();
  } else {
    render();
    send("ready");
  }
})();
