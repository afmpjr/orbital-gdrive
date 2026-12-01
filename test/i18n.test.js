"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.join(__dirname, "..");
const I18n = require(path.join(root, "I18n.js"));

test("detectLocale uses ORBITAL_LANG only and defaults to en", () => {
  const keys = ["ORBITAL_LANG", "LANG", "LC_ALL", "LC_MESSAGES"];
  const saved = {};
  for (const k of keys) {
    saved[k] = process.env[k];
    delete process.env[k];
  }
  try {
    assert.equal(I18n.detectLocale(), "en");
    process.env.LANG = "pt_BR.UTF-8";
    process.env.LC_ALL = "pt_BR.UTF-8";
    assert.equal(I18n.detectLocale(), "en");
    process.env.ORBITAL_LANG = "pt_BR";
    assert.equal(I18n.detectLocale(), "pt");
    process.env.ORBITAL_LANG = "en_GB";
    assert.equal(I18n.detectLocale(), "en");
  } finally {
    for (const k of keys) {
      if (saved[k] === undefined) delete process.env[k];
      else process.env[k] = saved[k];
    }
  }
});

test("every I18n.t / I18n.tn / tr / trn literal key has a pt-BR entry with matching placeholders", () => {
  const sources = [
    fs.readFileSync(path.join(root, "GDriveModel.js"), "utf8"),
    fs.readFileSync(path.join(root, "BarWidget.qml"), "utf8"),
    fs.readFileSync(path.join(root, "PanelContent.qml"), "utf8"),
    fs.readFileSync(path.join(root, "Panel.qml"), "utf8")
  ];

  const foundKeys = new Set();
  const singlePattern = /(?:I18n\.t|[^.\w]tr)\(\s*"([^"]+)"/g;
  const pluralPattern = /(?:I18n\.tn|[^.\w]trn)\([^,]+,\s*"([^"]+)"\s*,\s*"([^"]+)"/g;

  for (const src of sources) {
    let m;
    while ((m = singlePattern.exec(src)) !== null) foundKeys.add(m[1]);
    while ((m = pluralPattern.exec(src)) !== null) {
      foundKeys.add(m[1]);
      foundKeys.add(m[2]);
    }
  }

  assert.ok(foundKeys.size > 40, "expected to discover i18n keys");

  for (const key of foundKeys) {
    assert.equal(typeof I18n.pt[key], "string", "Missing pt translation for: " + key);
    assert.ok(I18n.pt[key].trim().length > 0, "Empty pt translation for: " + key);

    const enPlaceholders = key.match(/%[sd]/g) || [];
    const ptPlaceholders = I18n.pt[key].match(/%[sd]/g) || [];
    assert.deepEqual(ptPlaceholders, enPlaceholders, "Placeholder mismatch for: " + key);
  }
});

test("every key in I18n.pt is non-empty and placeholder-consistent", () => {
  for (const [enKey, ptVal] of Object.entries(I18n.pt)) {
    assert.equal(typeof ptVal, "string");
    assert.ok(ptVal.trim().length > 0, enKey);
    assert.deepEqual(ptVal.match(/%[sd]/g) || [], enKey.match(/%[sd]/g) || [], enKey);
  }
});
