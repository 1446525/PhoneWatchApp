import assert from "node:assert/strict";
import test from "node:test";
import { evaluateAlertConditions } from "./alert-policy.mjs";

const settings = { batteryThreshold: 20, staleMinutes: 30 };

test("battery alerts start at the configured threshold and pause while charging", () => {
  assert.equal(evaluateAlertConditions({ battery: { level: 0.2, state: "unplugged" } }, null, settings).batteryLow, true);
  assert.equal(evaluateAlertConditions({ battery: { level: 0.21, state: "unplugged" } }, null, settings).batteryLow, false);
  assert.equal(evaluateAlertConditions({ battery: { level: 0.1, state: "charging" } }, null, settings).batteryLow, false);
});

test("stale sync alerts begin at the configured age and ignore missing timestamps", () => {
  const now = Date.parse("2025-01-01T00:30:00Z");
  assert.equal(evaluateAlertConditions(null, "2025-01-01T00:00:00Z", settings, now).staleSync, true);
  assert.equal(evaluateAlertConditions(null, "2025-01-01T00:01:00Z", settings, now).staleSync, false);
  assert.equal(evaluateAlertConditions(null, null, settings, now).staleSync, false);
});
