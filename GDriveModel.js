// GDriveModel.js — Pure, Qt-free data model, formatters, and WCAG palette math
// for the orbital.gdrive Omarchy plugin. Designed for deterministic Node.js testing.

var _i18n = null;
if (typeof require !== "undefined") {
  try {
    _i18n = require("./I18n.js");
  } catch (e) {}
}

function setI18n(instance) {
  _i18n = instance;
}

function tr(key, params, locale) {
  if (_i18n && typeof _i18n.t === "function") {
    return _i18n.t(key, params, locale);
  }
  if (params !== undefined && params !== null) {
    var args = Array.isArray(params) ? params : [params];
    var idx = 0;
    return String(key).replace(/%[sd]/g, function() {
      return idx < args.length ? String(args[idx++]) : "";
    });
  }
  return String(key);
}

function trn(n, singularKey, pluralKey, params, locale) {
  if (_i18n && typeof _i18n.tn === "function") {
    return _i18n.tn(n, singularKey, pluralKey, params, locale);
  }
  return tr(Number(n) === 1 ? singularKey : pluralKey, params, locale);
}

var SUPPORTED_SCHEMA_VERSION = 1;
var MAX_LOG_LINES = 30;
var NORMAL_REFRESH_MS = 60000;
var FAST_REFRESH_MS = 10000;
var STATUS_TIMEOUT_MS = 15000;
var ACTION_TIMEOUT_MS = 30000;
var PAUSE_DURATIONS = ["1h", "24h", "7d"];
var DEFAULT_PAUSE_DURATION = "24h";
var MAX_PANEL_HEIGHT_RATIO = 0.70;
var MIN_PANEL_HEIGHT = 220;

function usableScreenHeight(screenHeight, barThickness, edgeInset) {
  var h = Number(screenHeight);
  if (!isFinite(h) || h <= 0) return 0;
  var barT = Math.max(0, Number(barThickness) || 0);
  var inset = Math.max(0, Number(edgeInset) || 0);
  return Math.max(0, h - barT - inset * 2);
}

function maxPanelHeight(screenHeight, barThickness, edgeInset, maxRatio) {
  var usable = usableScreenHeight(screenHeight, barThickness, edgeInset);
  if (usable <= 0) return 0;
  var ratio = (typeof maxRatio === "number" && isFinite(maxRatio) && maxRatio > 0 && maxRatio <= 1)
    ? maxRatio
    : MAX_PANEL_HEIGHT_RATIO;
  var capped = Math.round(usable * ratio);
  return Math.min(usable, Math.max(MIN_PANEL_HEIGHT, capped));
}

function formatStatValue(val, locale) {
  return (val !== null && val !== undefined) ? String(val) : tr("N/D", null, locale);
}

function syncMetricBlocks(counts, locale) {
  var c = counts || {};
  var conflicts = Number(c.conflicts || 0);
  var errors = Number(c.errors || 0);
  return [
    { key: "transferred", label: tr("Transferred", null, locale), value: formatStatValue(c.transferred, locale), warn: false, alert: false },
    { key: "deleted", label: tr("Deleted", null, locale), value: formatStatValue(c.deleted, locale), warn: false, alert: false },
    { key: "conflicts", label: tr("Conflicts", null, locale), value: formatStatValue(c.conflicts, locale), warn: conflicts > 0, alert: false },
    { key: "errors", label: tr("Errors", null, locale), value: formatStatValue(c.errors, locale), warn: false, alert: errors > 0 }
  ];
}

function backupMetricBlocks(summary, locale) {
  var s = summary || {};
  var envFailed = Number(s.env_failed || 0);
  return [
    { key: "postgres_dumps", label: tr("Postgres dumps", null, locale), value: formatStatValue(s.postgres_dumps, locale), warn: false, alert: false },
    { key: "ai_memory_archives", label: tr("ai-memory archives", null, locale), value: formatStatValue(s.ai_memory_archives, locale), warn: false, alert: false },
    { key: "env_sent", label: tr(".env sent", null, locale), value: formatStatValue(s.env_sent, locale), warn: false, alert: false },
    { key: "env_failed", label: tr(".env failed", null, locale), value: formatStatValue(s.env_failed, locale), warn: false, alert: envFailed > 0 }
  ];
}

var VALID_OVERALL = {
  ok: true,
  syncing: true,
  warning: true,
  error: true,
  paused: true,
  never: true,
  not_configured: true
};

var VALID_UNIT_STATES = {
  ok: true,
  syncing: true,
  warning: true,
  error: true,
  paused: true,
  never: true,
  not_configured: true
};

var LOCAL_ICONS = [
  "cloud-ok-symbolic",
  "cloud-syncing-symbolic",
  "cloud-warning-symbolic",
  "cloud-error-symbolic",
  "cloud-paused-symbolic",
  "cloud-unavailable-symbolic",
  "sync-now-symbolic",
  "pause-symbolic",
  "play-symbolic",
  "folder-open-symbolic",
  "drive-harddisk-symbolic",
  "backup-shield-symbolic",
  "document-export-symbolic",
  "terminal-log-symbolic",
  "refresh-symbolic",
  "chevron-right-symbolic"
];

function toNullableNumber(val) {
  if (val === null || val === undefined || val === "") return null;
  var n = Number(val);
  return isFinite(n) ? n : null;
}

function toStringOrEmpty(val) {
  if (val === null || val === undefined) return "";
  return String(val);
}

function normalizeUnitState(raw, fallback) {
  var s = String(raw || "").trim().toLowerCase();
  if (VALID_UNIT_STATES[s]) return s;
  return fallback || "never";
}

function normalizeLastRun(raw) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw)) return null;
  return {
    started_at: toStringOrEmpty(raw.started_at),
    finished_at: toStringOrEmpty(raw.finished_at),
    duration_s: toNullableNumber(raw.duration_s),
    result: toStringOrEmpty(raw.result),
    exit_code: toNullableNumber(raw.exit_code)
  };
}

function normalizeLog(rawLog, limit) {
  var maxLines = typeof limit === "number" && limit > 0 ? Math.min(limit, MAX_LOG_LINES) : MAX_LOG_LINES;
  if (!Array.isArray(rawLog) || rawLog.length === 0) return [];
  var sliced = rawLog.length > maxLines ? rawLog.slice(rawLog.length - maxLines) : rawLog.slice();
  var out = [];
  for (var i = 0; i < sliced.length; i++) {
    var entry = sliced[i];
    if (!entry || typeof entry !== "object") continue;
    var lvl = String(entry.level || "INFO").toUpperCase();
    if (lvl === "WARNING") lvl = "WARN";
    if (lvl !== "ERROR" && lvl !== "WARN" && lvl !== "INFO") lvl = "INFO";
    var msg = toStringOrEmpty(entry.message).trim();
    if (!msg) continue;
    out.push({
      ts: toStringOrEmpty(entry.ts),
      level: lvl,
      message: msg
    });
  }
  return out;
}

function isSectionConfigured(section) {
  if (!section || typeof section !== "object") return false;
  var st = String(section.state || "").trim().toLowerCase();
  return st !== "" && st !== "not_configured";
}

function hasAnyConfiguredSection(statusObj) {
  if (!statusObj || typeof statusObj !== "object") return false;
  return isSectionConfigured(statusObj.sync)
    || isSectionConfigured(statusObj.export)
    || isSectionConfigured(statusObj.backup);
}

function deriveOverallFromUnits(syncState, exportState, backupState, isPaused) {
  var states = [syncState, exportState, backupState].filter(function(s) {
    return s && s !== "not_configured";
  });
  if (states.length === 0) return "not_configured";
  if (states.indexOf("error") !== -1) return "error";
  if (states.indexOf("warning") !== -1 || states.indexOf("never") !== -1) return "warning";
  if (states.indexOf("syncing") !== -1) return "syncing";
  if (isPaused || states.indexOf("paused") !== -1) return "paused";
  return "ok";
}

/**
 * Defensively parses raw `gdrive-status --json` stdout.
 * Handles missing fields, null sections, and future schema versions without throwing.
 * @param {string} rawText
 * @returns {{ valid: boolean, status: object|null, futureSchema: boolean, schemaVersion: number|null, error?: string }}
 */
function parseStatus(rawText) {
  if (rawText === null || rawText === undefined) {
    return { valid: false, status: null, futureSchema: false, schemaVersion: null, error: "Null input" };
  }
  var text = String(rawText).trim();
  if (text.length === 0) {
    return { valid: false, status: null, futureSchema: false, schemaVersion: null, error: "Empty input" };
  }

  var parsed;
  try {
    parsed = JSON.parse(text);
  } catch (err) {
    return { valid: false, status: null, futureSchema: false, schemaVersion: null, error: err.message };
  }

  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { valid: false, status: null, futureSchema: false, schemaVersion: null, error: "Payload must be an object" };
  }

  var schemaVersion = toNullableNumber(parsed.schema_version);
  if (schemaVersion !== null && schemaVersion < 1) {
    return { valid: false, status: null, futureSchema: false, schemaVersion: schemaVersion, error: "Invalid schema_version" };
  }
  var futureSchema = schemaVersion !== null && schemaVersion > SUPPORTED_SCHEMA_VERSION;

  var rawPaused = (parsed.paused && typeof parsed.paused === "object" && !Array.isArray(parsed.paused)) ? parsed.paused : {};
  var paused = {
    is_paused: rawPaused.is_paused === true,
    since: toStringOrEmpty(rawPaused.since),
    resume_at: toStringOrEmpty(rawPaused.resume_at)
  };

  var rawSync = (parsed.sync && typeof parsed.sync === "object" && !Array.isArray(parsed.sync)) ? parsed.sync : {};
  var rawCounts = (rawSync.last_counts && typeof rawSync.last_counts === "object" && !Array.isArray(rawSync.last_counts)) ? rawSync.last_counts : {};
  var sync = {
    state: normalizeUnitState(rawSync.state, "never"),
    last_run: normalizeLastRun(rawSync.last_run),
    next_run: toStringOrEmpty(rawSync.next_run),
    timer_active: rawSync.timer_active === true,
    local_dir: toStringOrEmpty(rawSync.local_dir),
    local_size_bytes: toNullableNumber(rawSync.local_size_bytes),
    local_files: toNullableNumber(rawSync.local_files),
    last_counts: {
      transferred: toNullableNumber(rawCounts.transferred),
      deleted: toNullableNumber(rawCounts.deleted),
      conflicts: toNullableNumber(rawCounts.conflicts),
      errors: toNullableNumber(rawCounts.errors)
    }
  };

  var rawExport = (parsed.export && typeof parsed.export === "object" && !Array.isArray(parsed.export)) ? parsed.export : {};
  var exportInfo = {
    state: normalizeUnitState(rawExport.state, "never"),
    last_run: normalizeLastRun(rawExport.last_run),
    next_run: toStringOrEmpty(rawExport.next_run),
    timer_active: rawExport.timer_active === true,
    export_dir: toStringOrEmpty(rawExport.export_dir),
    exported_files: toNullableNumber(rawExport.exported_files),
    export_size_bytes: toNullableNumber(rawExport.export_size_bytes)
  };

  var rawBackup = (parsed.backup && typeof parsed.backup === "object" && !Array.isArray(parsed.backup)) ? parsed.backup : {};
  var rawSummary = (rawBackup.last_log_summary && typeof rawBackup.last_log_summary === "object" && !Array.isArray(rawBackup.last_log_summary))
    ? rawBackup.last_log_summary : {};
  var rawFailedStages = Array.isArray(rawSummary.failed_stages) ? rawSummary.failed_stages : [];
  var failedStages = [];
  for (var fi = 0; fi < rawFailedStages.length; fi++) {
    var st = toStringOrEmpty(rawFailedStages[fi]).trim();
    if (st) failedStages.push(st);
  }
  var backup = {
    state: normalizeUnitState(rawBackup.state, "never"),
    last_run: normalizeLastRun(rawBackup.last_run),
    next_run: toStringOrEmpty(rawBackup.next_run),
    timer_active: rawBackup.timer_active === true,
    last_log_summary: {
      postgres_dumps: toNullableNumber(rawSummary.postgres_dumps),
      ai_memory_archives: toNullableNumber(rawSummary.ai_memory_archives),
      env_sent: toNullableNumber(rawSummary.env_sent),
      env_failed: toNullableNumber(rawSummary.env_failed),
      failed_stages: failedStages
    },
    remote_size_bytes: toNullableNumber(rawBackup.remote_size_bytes)
  };

  var rawDisk = (parsed.disk && typeof parsed.disk === "object" && !Array.isArray(parsed.disk)) ? parsed.disk : {};
  var disk = {
    mount: toStringOrEmpty(rawDisk.mount),
    total_bytes: toNullableNumber(rawDisk.total_bytes),
    free_bytes: toNullableNumber(rawDisk.free_bytes),
    used_percent: toNullableNumber(rawDisk.used_percent)
  };

  var rawOverall = String(parsed.overall || "").trim().toLowerCase();
  var overall = VALID_OVERALL[rawOverall]
    ? rawOverall
    : deriveOverallFromUnits(sync.state, exportInfo.state, backup.state, paused.is_paused);

  return {
    valid: true,
    futureSchema: futureSchema,
    schemaVersion: schemaVersion,
    status: {
      schema_version: schemaVersion,
      generated_at: toStringOrEmpty(parsed.generated_at),
      overall: overall,
      sync: sync,
      export: exportInfo,
      backup: backup,
      disk: disk,
      paused: paused,
      log: normalizeLog(parsed.log, MAX_LOG_LINES)
    }
  };
}

function resolveOverallStatus(statusObj, isValid) {
  if (!isValid || !statusObj) return "unavailable";
  var ov = String(statusObj.overall || "").trim().toLowerCase();
  return VALID_OVERALL[ov] ? ov : "warning";
}

/**
 * Mirrors Doctor's shouldShowBarWidget contract:
 * - If showOnlyOnAnomaly === false, always visible.
 * - If hasInitialRead === false, stay hidden to prevent startup flash.
 * - Otherwise hidden when overall is "ok" or "never"; visible for
 *   "syncing", "warning", "error", "paused", and "unavailable".
 */
function shouldShowBarWidget(overall, showOnlyOnAnomaly, hasInitialRead) {
  if (showOnlyOnAnomaly === false) return true;
  if (hasInitialRead === false) return false;
  var ov = String(overall || "").trim().toLowerCase();
  if (ov === "ok" || ov === "never" || ov === "not_configured") return false;
  return true;
}

function refreshIntervalMs(panelOpened, overall) {
  if (panelOpened === true || String(overall || "").toLowerCase() === "syncing") {
    return FAST_REFRESH_MS;
  }
  return NORMAL_REFRESH_MS;
}

function iconForStatus(overall) {
  switch (String(overall || "").toLowerCase()) {
  case "ok":
    return "cloud-ok-symbolic";
  case "syncing":
    return "cloud-syncing-symbolic";
  case "warning":
    return "cloud-warning-symbolic";
  case "error":
    return "cloud-error-symbolic";
  case "paused":
    return "cloud-paused-symbolic";
  default:
    return "cloud-unavailable-symbolic";
  }
}

function badgeTextForStatus(overall, locale) {
  switch (String(overall || "").toLowerCase()) {
  case "ok":
    return tr("SYNCED", null, locale);
  case "syncing":
    return tr("SYNCING", null, locale);
  case "warning":
    return tr("WARNING", null, locale);
  case "error":
    return tr("ERROR", null, locale);
  case "paused":
    return tr("PAUSED", null, locale);
  case "never":
    return tr("NEVER RUN", null, locale);
  case "not_configured":
    return tr("NOT CONFIGURED", null, locale);
  default:
    return tr("UNAVAILABLE", null, locale);
  }
}

function unitStateLabel(state, locale) {
  switch (String(state || "").toLowerCase()) {
  case "ok":
    return tr("Ok", null, locale);
  case "syncing":
    return tr("Syncing", null, locale);
  case "warning":
    return tr("Warning", null, locale);
  case "error":
    return tr("Error", null, locale);
  case "paused":
    return tr("Paused", null, locale);
  case "never":
    return tr("Never", null, locale);
  case "not_configured":
    return tr("Not configured", null, locale);
  default:
    return tr("Unavailable", null, locale);
  }
}

function statusColor(overall, palette, forText) {
  var p = palette || {};
  var ov = String(overall || "").toLowerCase();
  if (ov === "error") {
    return (forText ? (p.urgentText || p.dangerText || p.urgent || p.dangerBase) : (p.urgent || p.dangerBase)) || "#E86A6A";
  }
  if (ov === "warning") {
    return (forText ? (p.warningText || p.warning) : p.warning) || "#D9B66A";
  }
  if (ov === "syncing") {
    return (forText ? (p.accentText || p.accent) : p.accent) || "#39A9FF";
  }
  if (ov === "ok") {
    return (forText ? (p.successText || p.success) : p.success) || "#7BC29A";
  }
  return p.textSecondary || "#91A4BB";
}

function formatBytes(bytes, locale) {
  if (bytes === null || bytes === undefined || isNaN(Number(bytes))) {
    return tr("N/D", null, locale);
  }
  var n = Number(bytes);
  if (n < 0) return tr("N/D", null, locale);
  if (n === 0) return "0 B";
  var k = 1024;
  var units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
  var i = Math.floor(Math.log(n) / Math.log(k));
  if (i >= units.length) i = units.length - 1;
  var formatted = (n / Math.pow(k, i)).toFixed(i === 0 ? 0 : 1);
  if (formatted.slice(-2) === ".0") formatted = formatted.slice(0, -2);
  return formatted + " " + units[i];
}

function formatPercent(value, locale) {
  if (value === null || value === undefined || isNaN(Number(value))) {
    return tr("N/D", null, locale);
  }
  var rounded = Math.round(Number(value) * 10) / 10;
  return rounded + "%";
}

function formatDurationSeconds(seconds, locale) {
  if (seconds === null || seconds === undefined || isNaN(Number(seconds))) {
    return tr("N/D", null, locale);
  }
  var total = Math.max(0, Math.round(Number(seconds)));
  if (total < 60) return total + "s";
  var mins = Math.floor(total / 60);
  var remSec = total % 60;
  if (mins < 60) {
    return remSec > 0 ? mins + "m " + remSec + "s" : mins + "m";
  }
  var hours = Math.floor(mins / 60);
  var remMin = mins % 60;
  if (hours < 24) {
    return remMin > 0 ? hours + "h " + remMin + "m" : hours + "h";
  }
  var days = Math.floor(hours / 24);
  var remHours = hours % 24;
  return remHours > 0 ? days + "d " + remHours + "h" : days + "d";
}

function pad2(num) {
  return num < 10 ? "0" + num : String(num);
}

function extractLocalParts(epochMs, tzOffsetMinutes) {
  if (typeof tzOffsetMinutes === "number" && isFinite(tzOffsetMinutes)) {
    var shifted = new Date(epochMs + tzOffsetMinutes * 60000);
    return {
      year: shifted.getUTCFullYear(),
      month: shifted.getUTCMonth() + 1,
      day: shifted.getUTCDate(),
      hours: shifted.getUTCHours(),
      minutes: shifted.getUTCMinutes(),
      seconds: shifted.getUTCSeconds()
    };
  }
  var d = new Date(epochMs);
  return {
    year: d.getFullYear(),
    month: d.getMonth() + 1,
    day: d.getDate(),
    hours: d.getHours(),
    minutes: d.getMinutes(),
    seconds: d.getSeconds()
  };
}

function dayIndexFromParts(parts) {
  return Math.floor(Date.UTC(parts.year, parts.month - 1, parts.day) / 86400000);
}

function formatLocalTime(isoOrMs, locale, tzOffsetMinutes, includeSeconds) {
  if (isoOrMs === null || isoOrMs === undefined || isoOrMs === "") return tr("N/D", null, locale);
  var epoch = typeof isoOrMs === "number" ? isoOrMs : Date.parse(String(isoOrMs));
  if (isNaN(epoch) || epoch <= 0) return tr("N/D", null, locale);
  var p = extractLocalParts(epoch, tzOffsetMinutes);
  var base = pad2(p.hours) + ":" + pad2(p.minutes);
  return includeSeconds ? base + ":" + pad2(p.seconds) : base;
}

function formatLocalDateTime(isoOrMs, nowEpochMs, locale, tzOffsetMinutes) {
  if (isoOrMs === null || isoOrMs === undefined || isoOrMs === "") return tr("N/D", null, locale);
  var epoch = typeof isoOrMs === "number" ? isoOrMs : Date.parse(String(isoOrMs));
  if (isNaN(epoch) || epoch <= 0) return tr("N/D", null, locale);
  var p = extractLocalParts(epoch, tzOffsetMinutes);
  var hm = pad2(p.hours) + ":" + pad2(p.minutes);
  var now = (nowEpochMs !== undefined && nowEpochMs !== null) ? Number(nowEpochMs) : Date.now();
  if (isFinite(now) && now > 0) {
    var nowParts = extractLocalParts(now, tzOffsetMinutes);
    var deltaDays = dayIndexFromParts(p) - dayIndexFromParts(nowParts);
    if (deltaDays === 0) return tr("Today %s", [hm], locale);
    if (deltaDays === 1) return tr("Tomorrow %s", [hm], locale);
    if (deltaDays === -1) return tr("Yesterday %s", [hm], locale);
  }
  return pad2(p.day) + "/" + pad2(p.month) + " " + hm;
}

function relativeTime(isoOrMs, nowEpochMs, locale) {
  if (isoOrMs === null || isoOrMs === undefined || isoOrMs === "") return tr("N/D", null, locale);
  var epoch = typeof isoOrMs === "number" ? isoOrMs : Date.parse(String(isoOrMs));
  if (isNaN(epoch) || epoch <= 0) return tr("N/D", null, locale);
  var now = (nowEpochMs !== undefined && nowEpochMs !== null) ? Number(nowEpochMs) : Date.now();
  var diffSec = Math.floor((now - epoch) / 1000);
  if (diffSec < 0) {
    return tr("in %s", [formatDurationSeconds(-diffSec, locale)], locale);
  }
  if (diffSec < 5) return tr("now", null, locale);
  if (diffSec < 60) return tr("%ss ago", [diffSec], locale);
  var mins = Math.floor(diffSec / 60);
  if (mins < 60) return tr("%sm ago", [mins], locale);
  var hours = Math.floor(mins / 60);
  if (hours < 24) return tr("%sh ago", [hours], locale);
  var days = Math.floor(hours / 24);
  return tr("%sd ago", [days], locale);
}

function remainingSeconds(isoOrMs, nowEpochMs) {
  if (!isoOrMs) return null;
  var epoch = typeof isoOrMs === "number" ? isoOrMs : Date.parse(String(isoOrMs));
  if (isNaN(epoch) || epoch <= 0) return null;
  var now = (nowEpochMs !== undefined && nowEpochMs !== null) ? Number(nowEpochMs) : Date.now();
  return Math.max(0, Math.floor((epoch - now) / 1000));
}

function tooltipFor(statusObj, overall, locale, nowEpochMs, tzOffsetMinutes) {
  switch (String(overall || "").toLowerCase()) {
  case "ok":
    return tr("Google Drive: Synced", null, locale);
  case "syncing":
    return tr("Google Drive: Syncing...", null, locale);
  case "warning":
    return tr("Google Drive: Warning", null, locale);
  case "error":
    return tr("Google Drive: Error", null, locale);
  case "paused": {
    var resumeAt = statusObj && statusObj.paused ? statusObj.paused.resume_at : "";
    if (resumeAt) {
      var formatted = formatLocalDateTime(resumeAt, nowEpochMs, locale, tzOffsetMinutes);
      return tr("Google Drive: Paused (until %s)", [formatted], locale);
    }
    return tr("Google Drive: Paused", null, locale);
  }
  case "never":
    return tr("Google Drive: Never synced", null, locale);
  case "not_configured":
    return tr("Google Drive: Not configured", null, locale);
  default:
    return tr("Google Drive: Status unavailable", null, locale);
  }
}

function normalizePauseDuration(duration) {
  var d = String(duration || "").trim().toLowerCase();
  if (PAUSE_DURATIONS.indexOf(d) !== -1) return d;
  return DEFAULT_PAUSE_DURATION;
}

function buildActionArgs(actionName, pauseDuration) {
  if (actionName === "sync-now") return ["--sync-now"];
  if (actionName === "pause") return ["--pause", "--for", normalizePauseDuration(pauseDuration)];
  if (actionName === "resume") return ["--resume"];
  return [];
}

function parseActionOutput(actionName, exitCode, stdoutText, stderrText, pauseDuration, locale) {
  var rawOut = String(stdoutText || "").trim();
  var rawErr = String(stderrText || "").trim();

  if (exitCode === 127) {
    return { ok: false, message: tr("Command not found: gdrive-status", null, locale) };
  }

  var parsed = null;
  if (rawOut.length > 0) {
    try {
      parsed = JSON.parse(rawOut);
    } catch (e) {
      parsed = null;
    }
  }

  if (exitCode !== 0) {
    var reason = parsed && parsed.reason ? String(parsed.reason) : (rawErr || rawOut);
    if (reason) {
      return { ok: false, message: tr("Action failed: %s", [reason], locale) };
    }
    return { ok: false, message: tr("Action failed (exit %d).", [exitCode], locale) };
  }

  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return { ok: false, message: tr("Invalid response from gdrive-status.", null, locale) };
  }

  if (actionName === "sync-now") {
    if (parsed.started === true) {
      return { ok: true, message: tr("Sync started.", null, locale) };
    }
    if (Number(parsed.exit_code) === 75) {
      return { ok: false, busy: true, message: tr("Busy: another sync or backup holds the lock.", null, locale) };
    }
    var syncReason = String(parsed.reason || "");
    if (syncReason.indexOf("already active") !== -1) {
      return { ok: true, message: tr("Sync already running.", null, locale) };
    }
    return {
      ok: false,
      message: syncReason
        ? tr("Action failed: %s", [syncReason], locale)
        : tr("Action failed (exit %d).", [Number(parsed.exit_code) || 1], locale)
    };
  }

  if (actionName === "pause") {
    if (parsed.paused === true) {
      var dur = normalizePauseDuration(pauseDuration);
      return { ok: true, message: tr("Sync paused for %s.", [dur], locale) };
    }
    var pauseReason = String(parsed.reason || "");
    return {
      ok: false,
      message: pauseReason
        ? tr("Action failed: %s", [pauseReason], locale)
        : tr("Invalid response from gdrive-status.", null, locale)
    };
  }

  if (actionName === "resume") {
    if (parsed.resumed === true) {
      return { ok: true, message: tr("Sync resumed.", null, locale) };
    }
    var resumeReason = String(parsed.reason || "");
    return {
      ok: false,
      message: resumeReason
        ? tr("Action failed: %s", [resumeReason], locale)
        : tr("Invalid response from gdrive-status.", null, locale)
    };
  }

  return { ok: false, message: tr("Invalid response from gdrive-status.", null, locale) };
}

function statusErrorText(kind, exitCode, stderrText, locale) {
  if (kind === "timeout") return tr("Status check timed out.", null, locale);
  if (kind === "invalid") return tr("Invalid JSON from gdrive-status.", null, locale);
  if (exitCode === 127) return tr("Command not found: gdrive-status", null, locale);
  var msg = String(stderrText || "").trim();
  if (msg.length > 0) {
    var firstLine = msg.split("\n")[0];
    if (firstLine.length > 140) firstLine = firstLine.slice(0, 137) + "...";
    return firstLine;
  }
  return tr("Status check exited with code %d.", [Number(exitCode) || 1], locale);
}

// ---------------------------------------------------------------------------
// WCAG 2.x contrast & adaptive dark/light palette helpers (aligned with
// orbital.tray / orbital.indicators so popup works on any Orbital theme).
// ---------------------------------------------------------------------------

function channelLuminance(value) {
  var v = Math.max(0, Math.min(1, Number(value) || 0));
  return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
}

function relativeLuminance(color) {
  return 0.2126 * channelLuminance(color.r)
    + 0.7152 * channelLuminance(color.g)
    + 0.0722 * channelLuminance(color.b);
}

function contrastRatio(a, b) {
  var la = relativeLuminance(a);
  var lb = relativeLuminance(b);
  var hi = Math.max(la, lb);
  var lo = Math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

function flatten(color, backdrop) {
  var alpha = color.a === undefined ? 1 : Math.max(0, Math.min(1, Number(color.a)));
  return {
    r: color.r * alpha + backdrop.r * (1 - alpha),
    g: color.g * alpha + backdrop.g * (1 - alpha),
    b: color.b * alpha + backdrop.b * (1 - alpha),
    a: 1
  };
}

function worstCaseContrast(foreground, background) {
  var black = { r: 0, g: 0, b: 0, a: 1 };
  var white = { r: 1, g: 1, b: 1, a: 1 };
  var onBlack = flatten(background, black);
  var onWhite = flatten(background, white);
  return Math.min(
    contrastRatio(flatten(foreground, onBlack), onBlack),
    contrastRatio(flatten(foreground, onWhite), onWhite));
}

function readableColor(preferred, background, minimum) {
  var need = minimum === undefined ? 4.5 : minimum;
  if (worstCaseContrast(preferred, background) >= need) return preferred;
  var dark = { r: 0, g: 0, b: 0, a: 1 };
  var light = { r: 1, g: 1, b: 1, a: 1 };
  return worstCaseContrast(dark, background) >= worstCaseContrast(light, background) ? dark : light;
}

function textPixels(base, floor) {
  var size = Math.round(Number(base));
  var minimum = Math.round(Number(floor));
  return Math.max(isFinite(size) ? size : 0, isFinite(minimum) ? minimum : 0);
}

var LINE_HEIGHT_FACTOR = 1.35;

function composeOver(top, base) {
  var ta = top.a === undefined ? 1 : Math.max(0, Math.min(1, Number(top.a)));
  var ba = base.a === undefined ? 1 : Math.max(0, Math.min(1, Number(base.a)));
  var alpha = ta + ba * (1 - ta);
  if (alpha <= 0) return { r: 0, g: 0, b: 0, a: 0 };
  return {
    r: (top.r * ta + base.r * ba * (1 - ta)) / alpha,
    g: (top.g * ta + base.g * ba * (1 - ta)) / alpha,
    b: (top.b * ta + base.b * ba * (1 - ta)) / alpha,
    a: alpha
  };
}

function withAlpha(color, alpha) {
  return { r: color.r, g: color.g, b: color.b, a: alpha };
}

function worstOverAll(foreground, backgrounds) {
  var worst = Infinity;
  for (var i = 0; i < backgrounds.length; i++) {
    worst = Math.min(worst, worstCaseContrast(foreground, backgrounds[i]));
  }
  return worst;
}

var CONTRAST_STEP = 0.04;
var CONTRAST_STEPS = 25;

function ensureContrast(fg, backgrounds, minimum, toward) {
  var need = minimum === undefined ? 4.5 : minimum;
  var surfaces = Array.isArray(backgrounds) ? backgrounds : [backgrounds];
  for (var step = 0; step <= CONTRAST_STEPS; step++) {
    var t = step * CONTRAST_STEP;
    var mixed = {
      r: fg.r * (1 - t) + toward.r * t,
      g: fg.g * (1 - t) + toward.g * t,
      b: fg.b * (1 - t) + toward.b * t,
      a: 1
    };
    if (worstOverAll(mixed, surfaces) >= need) return mixed;
  }
  return { r: toward.r, g: toward.g, b: toward.b, a: 1 };
}

var RAISED_ALPHA = 0.05;
var HOVER_ALPHA = 0.10;
var PRESSED_ALPHA = 0.16;
var OUTLINE_ALPHA = 0.22;
var HIGHLIGHT_ALPHA = 0.08;
var ACCENT_TINT_ALPHA = 0.16;
var URGENT_ROW_ALPHA = 0.12;
var SECONDARY_ALPHA_FLOOR = 0.72;
var SECONDARY_ALPHA_STEP = 0.04;

var BASE_WARNING = { r: 0.851, g: 0.714, b: 0.416, a: 1 }; // #D9B66A
var BASE_SUCCESS = { r: 0.482, g: 0.761, b: 0.604, a: 1 }; // #7BC29A

function popupSurfaces(card, text) {
  return [
    card,
    composeOver(withAlpha(text, RAISED_ALPHA), card),
    composeOver(withAlpha(text, HOVER_ALPHA), card),
    composeOver(withAlpha(text, PRESSED_ALPHA), card)
  ];
}

function secondaryAlpha(text, surfaces) {
  var steps = Math.round((1 - SECONDARY_ALPHA_FLOOR) / SECONDARY_ALPHA_STEP);
  for (var step = 0; step <= steps; step++) {
    var alpha = Math.round((SECONDARY_ALPHA_FLOOR + step * SECONDARY_ALPHA_STEP) * 100) / 100;
    if (worstOverAll(withAlpha(text, alpha), surfaces) >= 4.5) return alpha;
  }
  return 1;
}

function derivePalette(card, text, accent, urgent) {
  var readableText = readableColor(text, card, 4.5);
  var surfaces = popupSurfaces(card, readableText);
  var urgentRow = composeOver(withAlpha(urgent, URGENT_ROW_ALPHA), surfaces[1]);
  var onUrgentRow = surfaces.concat([urgentRow]);
  return {
    secondaryAlpha: secondaryAlpha(readableText, surfaces),
    urgentText: ensureContrast(urgent, onUrgentRow, 4.5, readableText),
    urgentGlyph: ensureContrast(urgent, onUrgentRow, 3, readableText),
    accent: ensureContrast(accent, surfaces, 3, readableText),
    accentText: ensureContrast(accent, surfaces, 4.5, readableText),
    warning: ensureContrast(BASE_WARNING, surfaces, 3, readableText),
    warningText: ensureContrast(BASE_WARNING, surfaces, 4.5, readableText),
    success: ensureContrast(BASE_SUCCESS, surfaces, 3, readableText),
    successText: ensureContrast(BASE_SUCCESS, surfaces, 4.5, readableText)
  };
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    setI18n: setI18n,
    SUPPORTED_SCHEMA_VERSION: SUPPORTED_SCHEMA_VERSION,
    MAX_LOG_LINES: MAX_LOG_LINES,
    NORMAL_REFRESH_MS: NORMAL_REFRESH_MS,
    FAST_REFRESH_MS: FAST_REFRESH_MS,
    STATUS_TIMEOUT_MS: STATUS_TIMEOUT_MS,
    ACTION_TIMEOUT_MS: ACTION_TIMEOUT_MS,
    PAUSE_DURATIONS: PAUSE_DURATIONS,
    DEFAULT_PAUSE_DURATION: DEFAULT_PAUSE_DURATION,
    MAX_PANEL_HEIGHT_RATIO: MAX_PANEL_HEIGHT_RATIO,
    MIN_PANEL_HEIGHT: MIN_PANEL_HEIGHT,
    usableScreenHeight: usableScreenHeight,
    maxPanelHeight: maxPanelHeight,
    syncMetricBlocks: syncMetricBlocks,
    backupMetricBlocks: backupMetricBlocks,
    LOCAL_ICONS: LOCAL_ICONS,
    isSectionConfigured: isSectionConfigured,
    hasAnyConfiguredSection: hasAnyConfiguredSection,
    parseStatus: parseStatus,
    normalizeLog: normalizeLog,
    resolveOverallStatus: resolveOverallStatus,
    shouldShowBarWidget: shouldShowBarWidget,
    refreshIntervalMs: refreshIntervalMs,
    iconForStatus: iconForStatus,
    badgeTextForStatus: badgeTextForStatus,
    unitStateLabel: unitStateLabel,
    statusColor: statusColor,
    formatBytes: formatBytes,
    formatPercent: formatPercent,
    formatDurationSeconds: formatDurationSeconds,
    formatLocalTime: formatLocalTime,
    formatLocalDateTime: formatLocalDateTime,
    relativeTime: relativeTime,
    remainingSeconds: remainingSeconds,
    tooltipFor: tooltipFor,
    normalizePauseDuration: normalizePauseDuration,
    buildActionArgs: buildActionArgs,
    parseActionOutput: parseActionOutput,
    statusErrorText: statusErrorText,
    textPixels: textPixels,
    LINE_HEIGHT_FACTOR: LINE_HEIGHT_FACTOR,
    contrastRatio: contrastRatio,
    worstCaseContrast: worstCaseContrast,
    readableColor: readableColor,
    derivePalette: derivePalette,
    RAISED_ALPHA: RAISED_ALPHA,
    HOVER_ALPHA: HOVER_ALPHA,
    PRESSED_ALPHA: PRESSED_ALPHA,
    OUTLINE_ALPHA: OUTLINE_ALPHA,
    HIGHLIGHT_ALPHA: HIGHLIGHT_ALPHA,
    ACCENT_TINT_ALPHA: ACCENT_TINT_ALPHA,
    URGENT_ROW_ALPHA: URGENT_ROW_ALPHA
  };
}
