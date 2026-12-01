"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.join(__dirname, "..");
const manifest = JSON.parse(fs.readFileSync(path.join(root, "manifest.json"), "utf8"));
const Model = require(path.join(root, "GDriveModel.js"));

test("manifest.json follows Omarchy bar-widget schema v1", () => {
  assert.equal(manifest.schemaVersion, 1);
  assert.equal(manifest.id, "orbital.gdrive");
  assert.equal(manifest.version, "0.1.0");
  assert.ok(!manifest.id.startsWith("omarchy."));
  assert.deepEqual(manifest.kinds, ["bar-widget"]);
  assert.equal(manifest.entryPoints.barWidget, "BarWidget.qml");
  assert.equal(manifest.barWidget.allowMultiple, false);
  assert.equal(manifest.barWidget.defaultSection, "right");
  assert.ok(fs.existsSync(path.join(root, manifest.entryPoints.barWidget)));
});

test("QML files are self-contained, use Commons.Color, avoid shellConfig, and cap log lines at 30", () => {
  const qmlFiles = ["BarWidget.qml", "Panel.qml", "PanelContent.qml", "PopupTokens.qml", "SvgIcon.qml"];
  for (const file of qmlFiles) {
    const src = fs.readFileSync(path.join(root, file), "utf8");
    assert.doesNotMatch(src, /import "\.\.\//, file + " must not import outside plugin dir");
    assert.doesNotMatch(src, /shellConfig/, file + " must not depend on shell.shellConfig");
    assert.doesNotMatch(src, /(^|[^.\w])Color\.(foreground|popups|accent|background|text)/m, file + " must use Commons.Color");
    assert.doesNotMatch(src, /\/home\/[a-z0-9._-]+|\/mnt\/(?!storage\b)[a-z0-9._-]+/, file + " must not hardcode personal paths");
  }

  const panelSrc = fs.readFileSync(path.join(root, "PanelContent.qml"), "utf8");
  assert.match(panelSrc, /cappedLogEntries\.slice\(0,\s*Model\.MAX_LOG_LINES\)/);

  const barSrc = fs.readFileSync(path.join(root, "BarWidget.qml"), "utf8");
  assert.match(barSrc, /target:\s*"orbital\.gdrive"/);
  for (const fn of ["open", "close", "toggle", "refresh"]) {
    assert.match(barSrc, new RegExp("function\\s+" + fn + "\\("), "missing IPC method " + fn);
  }
});

test("every declared SVG icon exists in icons/ and contains pure vector SVG", () => {
  for (const name of Model.LOCAL_ICONS) {
    const svgPath = path.join(root, "icons", name + ".svg");
    assert.ok(fs.existsSync(svgPath), "Missing icon: " + svgPath);
    const svg = fs.readFileSync(svgPath, "utf8");
    assert.match(svg, /^<svg\b/);
    assert.match(svg, /#FFFFFF/);
  }
});
