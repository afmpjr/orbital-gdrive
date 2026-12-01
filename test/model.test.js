"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");

const I18n = require(path.join(__dirname, "..", "I18n.js"));
const Model = require(path.join(__dirname, "..", "GDriveModel.js"));
Model.setI18n(I18n);

const NOW = Date.parse("2026-12-01T12:00:00Z");

function samplePayload(overrides) {
  const base = {
    schema_version: 1,
    generated_at: "2026-12-01T11:59:30Z",
    overall: "ok",
    sync: {
      state: "ok",
      last_run: {
        started_at: "2026-12-01T04:30:00Z",
        finished_at: "2026-12-01T04:31:15Z",
        duration_s: 75,
        result: "success",
        exit_code: 0
      },
      next_run: "2026-12-02T04:30:00Z",
      timer_active: true,
      local_dir: "/data/drive",
      local_size_bytes: 5591836897,
      local_files: 2014,
      last_counts: {
        transferred: 1,
        deleted: 0,
        conflicts: 0,
        errors: 0
      }
    },
    export: {
      state: "ok",
      last_run: {
        started_at: "2026-12-01T05:00:00Z",
        finished_at: "2026-12-01T05:00:22Z",
        duration_s: 22,
        result: "success",
        exit_code: 0
      },
      next_run: "2026-12-02T05:00:00Z",
      timer_active: true,
      export_dir: "/data/drive-export",
      exported_files: 718,
      export_size_bytes: 141076635
    },
    backup: {
      state: "ok",
      last_run: {
        started_at: "2026-12-01T03:00:00Z",
        finished_at: "2026-12-01T03:02:10Z",
        duration_s: 130,
        result: "success",
        exit_code: 0
      },
      next_run: "2026-12-02T03:00:00Z",
      timer_active: true,
      last_log_summary: {
        postgres_dumps: 3,
        ai_memory_archives: 1,
        env_sent: 25,
        env_failed: 0,
        failed_stages: []
      },
      remote_size_bytes: null
    },
    disk: {
      mount: "/mnt/storage",
      total_bytes: 678081269760,
      free_bytes: 389947879424,
      used_percent: 42.4
    },
    paused: {
      is_paused: false,
      since: null,
      resume_at: null
    },
    log: [
      { ts: "2026-12-01T04:31:15Z", level: "INFO", message: "[sync] finished OK" }
    ]
  };
  return Object.assign(base, overrides || {});
}

test("shouldShowBarWidget mirrors Doctor visibility rules without startup flash", () => {
  // Never flash before first read when showOnlyOnAnomaly is enabled
  for (const st of ["ok", "never", "not_configured", "syncing", "warning", "error", "paused", "unavailable"]) {
    assert.equal(Model.shouldShowBarWidget(st, true, false), false, st);
  }

  // Clean bar for ok, never, and not_configured
  assert.equal(Model.shouldShowBarWidget("ok", true, true), false);
  assert.equal(Model.shouldShowBarWidget("never", true, true), false);
  assert.equal(Model.shouldShowBarWidget("not_configured", true, true), false);

  // Rises to bar on syncing, warning, error, paused, unavailable
  for (const st of ["syncing", "warning", "error", "paused", "unavailable"]) {
    assert.equal(Model.shouldShowBarWidget(st, true, true), true, st);
  }

  // Always visible if showOnlyOnAnomaly is disabled
  assert.equal(Model.shouldShowBarWidget("ok", false, false), true);
  assert.equal(Model.shouldShowBarWidget("ok", false, true), true);
  assert.equal(Model.shouldShowBarWidget("never", false, true), true);
  assert.equal(Model.shouldShowBarWidget("not_configured", false, true), true);
});

test("distinct SVG icons and labels exist for every macro state", () => {
  const states = ["ok", "syncing", "warning", "error", "paused", "unavailable"];
  const icons = new Set(states.map((s) => Model.iconForStatus(s)));
  assert.equal(icons.size, states.length);
  for (const icon of icons) {
    assert.ok(Model.LOCAL_ICONS.includes(icon), icon);
  }
  assert.equal(Model.badgeTextForStatus("ok", "en"), "SYNCED");
  assert.equal(Model.badgeTextForStatus("ok", "pt"), "SINCRONIZADO");
  assert.equal(Model.badgeTextForStatus("paused", "pt"), "PAUSADO");
  assert.equal(Model.badgeTextForStatus("unavailable", "pt"), "INDISPONÍVEL");
});

test("refreshIntervalMs uses 60s idle and 10s when panel open or syncing", () => {
  assert.equal(Model.refreshIntervalMs(false, "ok"), 60000);
  assert.equal(Model.refreshIntervalMs(false, "warning"), 60000);
  assert.equal(Model.refreshIntervalMs(true, "ok"), 10000);
  assert.equal(Model.refreshIntervalMs(false, "syncing"), 10000);
  assert.equal(Model.refreshIntervalMs(true, "syncing"), 10000);
});

test("parseStatus parses complete payload and handles incomplete / future schema defensively", () => {
  const full = Model.parseStatus(JSON.stringify(samplePayload()));
  assert.equal(full.valid, true);
  assert.equal(full.futureSchema, false);
  assert.equal(full.status.overall, "ok");
  assert.equal(full.status.sync.local_files, 2014);
  assert.equal(full.status.backup.remote_size_bytes, null);

  // Future schema version is accepted gracefully with futureSchema flag
  const future = Model.parseStatus(JSON.stringify({
    schema_version: 2,
    overall: "warning",
    extra_future_field: { foo: 1 },
    sync: { state: "warning" }
  }));
  assert.equal(future.valid, true);
  assert.equal(future.futureSchema, true);
  assert.equal(future.schemaVersion, 2);
  assert.equal(future.status.overall, "warning");
  assert.equal(future.status.export.state, "never");
  assert.deepEqual(future.status.backup.last_log_summary.failed_stages, []);
  assert.deepEqual(future.status.log, []);

  // Missing overall derives from unit states cleanly
  const derived = Model.parseStatus(JSON.stringify({
    schema_version: 1,
    sync: { state: "ok" },
    export: { state: "syncing" },
    backup: { state: "ok" }
  }));
  assert.equal(derived.valid, true);
  assert.equal(derived.status.overall, "syncing");

  // Invalid inputs never throw
  for (const bad of [null, undefined, "", "   ", "{bad json", "[]", "\"str\"", "{\"schema_version\":0}"]) {
    const res = Model.parseStatus(bad);
    assert.equal(res.valid, false);
    assert.equal(res.status, null);
    assert.equal(Model.resolveOverallStatus(res.status, res.valid), "unavailable");
  }
});

test("log normalisation handles empty logs and hard-caps at 30 lines", () => {
  assert.deepEqual(Model.normalizeLog(null), []);
  assert.deepEqual(Model.normalizeLog([]), []);

  const many = [];
  for (let i = 1; i <= 55; i++) {
    many.push({ ts: "2026-12-01T10:00:00Z", level: i % 5 === 0 ? "WARNING" : "INFO", message: "line " + i });
  }
  const capped = Model.normalizeLog(many, 100);
  assert.equal(capped.length, 30);
  assert.equal(capped[0].message, "line 26");
  assert.equal(capped[29].message, "line 55");
  assert.equal(capped[4].level, "WARN");

  const parsed = Model.parseStatus(JSON.stringify(samplePayload({ log: many })));
  assert.equal(parsed.status.log.length, 30);
});

test("formatters format bytes, percentages, durations, and UTC->local dates accurately", () => {
  assert.equal(Model.formatBytes(0), "0 B");
  assert.equal(Model.formatBytes(1024), "1 KiB");
  assert.equal(Model.formatBytes(141076635), "134.5 MiB");
  assert.equal(Model.formatBytes(5591836897), "5.2 GiB");
  assert.equal(Model.formatBytes(null), "N/D");

  assert.equal(Model.formatPercent(42.44), "42.4%");
  assert.equal(Model.formatPercent(undefined), "N/D");

  assert.equal(Model.formatDurationSeconds(45), "45s");
  assert.equal(Model.formatDurationSeconds(75), "1m 15s");
  assert.equal(Model.formatDurationSeconds(3600), "1h");
  assert.equal(Model.formatDurationSeconds(3720), "1h 2m");
  assert.equal(Model.formatDurationSeconds(90000), "1d 1h");

  // Deterministic timezone conversion: 04:30 UTC in UTC-3 (-180 min) is 01:30 local
  assert.equal(Model.formatLocalTime("2026-12-02T04:30:00Z", "en", -180, false), "01:30");
  assert.equal(Model.formatLocalTime("2026-12-02T04:30:05Z", "en", -180, true), "01:30:05");
  assert.equal(Model.formatLocalDateTime("2026-12-02T04:30:00Z", NOW, "en", -180), "Tomorrow 01:30");
  assert.equal(Model.formatLocalDateTime("2026-12-02T04:30:00Z", NOW, "pt", -180), "Amanhã 01:30");
  assert.equal(Model.formatLocalDateTime("2026-12-01T04:30:00Z", NOW, "pt", -180), "Hoje 01:30");
  assert.equal(Model.formatLocalDateTime("2026-12-04T03:00:00Z", NOW, "pt", -180), "04/12 00:00");

  // Relative time past and future
  assert.equal(Model.relativeTime("2026-12-01T11:59:58Z", NOW, "en"), "now");
  assert.equal(Model.relativeTime("2026-12-01T11:59:30Z", NOW, "pt"), "há 30s");
  assert.equal(Model.relativeTime("2026-12-01T13:30:00Z", NOW, "en"), "in 1h 30m");
  assert.equal(Model.relativeTime("2026-12-01T13:30:00Z", NOW, "pt"), "em 1h 30m");
});

test("action builders and error/result parsing handle all CLI outcomes", () => {
  assert.deepEqual(Model.buildActionArgs("sync-now"), ["--sync-now"]);
  assert.deepEqual(Model.buildActionArgs("pause"), ["--pause", "--for", "24h"]);
  assert.deepEqual(Model.buildActionArgs("pause", "1h"), ["--pause", "--for", "1h"]);
  assert.deepEqual(Model.buildActionArgs("pause", "7d"), ["--pause", "--for", "7d"]);
  assert.deepEqual(Model.buildActionArgs("pause", "invalid"), ["--pause", "--for", "24h"]);
  assert.deepEqual(Model.buildActionArgs("resume"), ["--resume"]);

  // Sync started
  assert.deepEqual(
    Model.parseActionOutput("sync-now", 0, JSON.stringify({ started: true }), "", "24h", "pt"),
    { ok: true, message: "Sincronização iniciada." }
  );

  // Sync lock busy (exit 0 + exit_code 75 in JSON)
  const busy = Model.parseActionOutput("sync-now", 0, JSON.stringify({ started: false, exit_code: 75, reason: "lock held" }), "", "24h", "en");
  assert.equal(busy.ok, false);
  assert.equal(busy.busy, true);
  assert.match(busy.message, /lock/i);

  // Already active
  const active = Model.parseActionOutput("sync-now", 0, JSON.stringify({ started: false, reason: "gdrive-bisync.service is already active" }), "", "24h", "pt");
  assert.equal(active.ok, true);

  // Pause & Resume
  assert.equal(Model.parseActionOutput("pause", 0, JSON.stringify({ paused: true }), "", "7d", "pt").message, "Sincronização pausada por 7d.");
  assert.equal(Model.parseActionOutput("resume", 0, JSON.stringify({ resumed: true }), "", "24h", "en").message, "Sync resumed.");

  // Missing command / non-zero exit / invalid JSON
  assert.equal(Model.parseActionOutput("sync-now", 127, "", "", "24h", "en").ok, false);
  assert.match(Model.parseActionOutput("pause", 1, JSON.stringify({ paused: false, reason: "dbus down" }), "", "24h", "en").message, /dbus down/);
  assert.equal(Model.parseActionOutput("resume", 0, "not-json", "", "24h", "en").ok, false);

  // Status error messages
  assert.equal(Model.statusErrorText("timeout", 1, "", "pt"), "Tempo esgotado ao consultar o estado.");
  assert.equal(Model.statusErrorText("invalid", 0, "", "en"), "Invalid JSON from gdrive-status.");
  assert.equal(Model.statusErrorText("exit", 127, "", "en"), "Command not found: gdrive-status");
});

test("WCAG palette derivation stays readable on both dark and light backgrounds", () => {
  const darkCard = { r: 0.02, g: 0.047, b: 0.086, a: 0.96 };
  const darkText = { r: 1, g: 1, b: 1, a: 1 };
  const darkPal = Model.derivePalette(darkCard, darkText, { r: 0.22, g: 0.66, b: 1, a: 1 }, { r: 0.91, g: 0.42, b: 0.42, a: 1 });
  assert.ok(Model.worstCaseContrast(darkPal.warningText, darkCard) >= 4.5);
  assert.ok(Model.worstCaseContrast(darkPal.successText, darkCard) >= 4.5);
  assert.ok(Model.worstCaseContrast(darkPal.urgentText, darkCard) >= 4.5);

  // Catppuccin Latte light surface
  const lightCard = { r: 0.937, g: 0.945, b: 0.961, a: 1 };
  const lightText = { r: 0.298, g: 0.310, b: 0.412, a: 1 };
  const lightPal = Model.derivePalette(lightCard, lightText, { r: 0.118, g: 0.40, b: 0.961, a: 1 }, { r: 0.824, g: 0.059, b: 0.224, a: 1 });
  assert.ok(Model.worstCaseContrast(lightPal.warningText, lightCard) >= 4.5);
  assert.ok(Model.worstCaseContrast(lightPal.successText, lightCard) >= 4.5);
  assert.ok(Model.worstCaseContrast(lightPal.urgentText, lightCard) >= 4.5);
  assert.ok(Model.worstCaseContrast(lightPal.accentText, lightCard) >= 4.5);
});

test("optional not_configured sections are ignored by overall and hidden cleanly", () => {
  const partial = Model.parseStatus(JSON.stringify({
    schema_version: 1,
    sync: { state: "ok", local_dir: "/data/drive" },
    export: { state: "not_configured" },
    backup: { state: "not_configured" }
  }));
  assert.equal(partial.valid, true);
  assert.equal(partial.status.overall, "ok");
  assert.equal(Model.isSectionConfigured(partial.status.sync), true);
  assert.equal(Model.isSectionConfigured(partial.status.export), false);
  assert.equal(Model.isSectionConfigured(partial.status.backup), false);
  assert.equal(Model.hasAnyConfiguredSection(partial.status), true);

  const none = Model.parseStatus(JSON.stringify({
    schema_version: 1,
    sync: { state: "not_configured" },
    export: { state: "not_configured" },
    backup: { state: "not_configured" }
  }));
  assert.equal(none.valid, true);
  assert.equal(none.status.overall, "not_configured");
  assert.equal(Model.hasAnyConfiguredSection(none.status), false);

  assert.equal(Model.badgeTextForStatus("not_configured", "en"), "NOT CONFIGURED");
  assert.equal(Model.badgeTextForStatus("not_configured", "pt"), "NÃO CONFIGURADO");
  assert.equal(Model.unitStateLabel("not_configured", "en"), "Not configured");
  assert.equal(Model.unitStateLabel("not_configured", "pt"), "Não configurado");
  assert.equal(Model.tooltipFor(none.status, "not_configured", "en"), "Google Drive: Not configured");
  assert.equal(Model.tooltipFor(none.status, "not_configured", "pt"), "Google Drive: Não configurado");
});

test("maxPanelHeight caps panel to ~70% of usable screen height without overlapping bar", () => {
  assert.equal(Model.maxPanelHeight(0, 28, 16), 0);
  assert.equal(Model.maxPanelHeight(-100, 28, 16), 0);

  // 1366x768 screen with 28px bottom bar and 16px edge insets -> usable = 708px, 70% = 496px
  const cap768 = Model.maxPanelHeight(768, 28, 16);
  assert.equal(cap768, 496);
  assert.ok(cap768 <= Math.round(708 * 0.72));
  assert.ok(cap768 + 28 + 16 * 2 <= 768);

  // 1920x1080 screen -> usable = 1020px, 70% = 714px
  const cap1080 = Model.maxPanelHeight(1080, 28, 16);
  assert.equal(cap1080, 714);
  assert.ok(cap1080 + 28 + 16 * 2 <= 1080);

  // Compact viewport never exceeds usable height
  const capSmall = Model.maxPanelHeight(300, 28, 16);
  assert.ok(capSmall <= 300 - 28 - 32);
  assert.ok(capSmall >= 220);
});

test("sync and backup metric block helpers return localised labels and values in en and pt", () => {
  const syncEn = Model.syncMetricBlocks({ transferred: 3, deleted: 1, conflicts: 2, errors: 0 }, "en");
  assert.equal(syncEn.length, 4);
  assert.deepEqual(syncEn.map((m) => m.label), ["Transferred", "Deleted", "Conflicts", "Errors"]);
  assert.deepEqual(syncEn.map((m) => m.value), ["3", "1", "2", "0"]);
  assert.equal(syncEn[2].warn, true);
  assert.equal(syncEn[3].alert, false);

  const syncPt = Model.syncMetricBlocks({ transferred: null, deleted: 0, conflicts: 0, errors: 4 }, "pt");
  assert.deepEqual(syncPt.map((m) => m.label), ["Transferidos", "Apagados", "Conflitos", "Erros"]);
  assert.equal(syncPt[0].value, "N/D");
  assert.equal(syncPt[3].alert, true);

  const backupEn = Model.backupMetricBlocks({ postgres_dumps: 3, ai_memory_archives: 1, env_sent: 25, env_failed: 0 }, "en");
  assert.equal(backupEn.length, 4);
  assert.deepEqual(backupEn.map((m) => m.label), ["Postgres dumps", "ai-memory archives", ".env sent", ".env failed"]);
  assert.deepEqual(backupEn.map((m) => m.value), ["3", "1", "25", "0"]);
  assert.equal(backupEn[3].alert, false);

  const backupPt = Model.backupMetricBlocks({ postgres_dumps: 2, ai_memory_archives: 1, env_sent: 10, env_failed: 1 }, "pt");
  assert.deepEqual(backupPt.map((m) => m.label), ["Dumps Postgres", "Arquivos ai-memory", ".env enviados", ".env com falha"]);
  assert.equal(backupPt[3].alert, true);

  for (const item of syncEn.concat(syncPt, backupEn, backupPt)) {
    assert.ok(item.label.length > 0 && item.label.length <= 20, "metric label too long: " + item.label);
  }
});
