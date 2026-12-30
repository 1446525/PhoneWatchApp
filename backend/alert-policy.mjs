export function evaluateAlertConditions(snapshot, lastSeenAt, settings, now = Date.now()) {
  const battery = snapshot && snapshot.battery;
  const rawLevel = battery && battery.level;
  const level = typeof rawLevel === "number" && Number.isFinite(rawLevel) && rawLevel >= 0 && rawLevel <= 1
    ? rawLevel
    : null;
  const batteryPercent = level === null ? null : Math.round(level * 100);
  const batteryState = String((battery && battery.state) || "unknown").toLowerCase();
  const batteryLow = batteryPercent !== null &&
    batteryPercent <= settings.batteryThreshold &&
    batteryState !== "charging" &&
    batteryState !== "full";
  const lastSeenMs = lastSeenAt ? Date.parse(String(lastSeenAt)) : NaN;
  const staleSync = Number.isFinite(lastSeenMs) &&
    now - lastSeenMs >= settings.staleMinutes * 60_000;

  return { batteryLow, batteryPercent, staleSync };
}
