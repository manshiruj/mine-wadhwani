// Live monitor agents: Air Quality (AQM device), Worker Health (Garmin watch) and PPE (drone images).
// Each runs on its own, applies fixed safety rules, stores its latest snapshot and raises an alert only when a
// problem is new or gets worse. The AI Health Manager then combines all three and explains what to do.
import { aqiGet, toSensorMap } from "../Controller/aqm.controller.js";
import { scoreHealth, runHealthManager } from "./health_manager.js";
import { fetchWatchSnapshot, garminEnabled } from "../Utils/garmin.js";
import MonitorSnapshotModel from "../Models/monitor_snapshot.model.js";
import AlertModel from "../Models/alert.model.js";
import { track } from "./agent_registry.js";

export const MINE = () => process.env.MONITOR_MINE_NAME || "Monitored site";
export const WORKER = () => process.env.WATCH_WORKER_NAME || "Worker 1";
const WATCH_STALE_MIN = () => Number(process.env.WATCH_STALE_MIN || 30);
const AQM_STALE_MIN = 30;
const SPO2_FRESH_MIN = 120;
const ALERT_TYPE = { air: "aqm", watch: "health", ppe: "ppe" };
const RANK = { medium: 1, high: 2, critical: 3 };

/** Findings that are new, or more severe than the same finding last time. */
export const newFindings = (prev = [], next = []) => {
  const before = new Map(prev.map((f) => [f.key, RANK[f.severity] ?? 0]));
  return next.filter((f) => (RANK[f.severity] ?? 0) > (before.get(f.key) ?? 0));
};

const save = async (kind, data, findings) => {
  const prev = await MonitorSnapshotModel.findOne({ kind }).lean();
  const fresh = newFindings(prev?.findings, findings);
  const snap = await MonitorSnapshotModel.findOneAndUpdate(
    { kind },
    { kind, mine_name: MINE(), data, findings, at: new Date() },
    { upsert: true, new: true },
  ).lean();
  for (const f of fresh) {
    await AlertModel.create({ mine_name: MINE(), type: ALERT_TYPE[kind], severity: f.severity, title: f.title, message: f.message, refId: snap._id });
  }
  const keys = (list = []) => list.map((f) => `${f.key}:${f.severity}`).sort().join("|");
  return { fresh: fresh.length, changed: keys(prev?.findings) !== keys(findings) };
};

// scoreHealth finding -> monitor finding (stable key so the same problem is not re-alerted every cycle).
const fromRule = (f) => ({
  key: `${f.source}:${f.parameter}`,
  severity: f.severity,
  title: `${f.parameter} ${f.value}${f.unit ? ` ${f.unit}` : ""}${f.limit !== undefined ? ` (limit ${f.limit}${f.unit && typeof f.limit === "number" ? ` ${f.unit}` : ""})` : ""}`,
  message:
    f.severity === "critical"
      ? "Critical: withdraw people from the area, ventilate and inform the mine manager."
      : "Over the safe limit: check the area/worker and correct it this shift.",
});

// ── Air Quality ─────────────────────────────────────────────────────────────

// Skip the Fahrenheit twin, the uncalibrated "Temp(orignal)", "Noise max" and secondary "Temp B"/"Humi B" sensors.
const AIR_SKIP = /fer\)|orignal|max|\sb$/i;
export const airInputs = (sensors) => {
  const out = {};
  for (const [name, s] of Object.entries(sensors)) if (!AIR_SKIP.test(name) && !(name in out)) out[name] = s.value;
  return out;
};

export const airFindings = (device, readings, now = new Date()) => {
  const updated = device.last_updated ? new Date(device.last_updated) : null;
  const ageMin = updated && !Number.isNaN(updated.getTime()) ? Math.round((now - updated) / 6e4) : null;
  const offline = device.isOnline === 0 || device.isOnline === false || (ageMin !== null && ageMin > AQM_STALE_MIN);
  // Old readings are neither proof of danger nor of safety, so limits are only checked on live data.
  if (offline) {
    return [{ key: "air:offline", severity: "high", title: `AQM device offline${device.timeago ? ` (last data ${String(device.timeago).trim()})` : ""}`, message: "Air quality is not being monitored. Check power, network and the device." }];
  }
  return scoreHealth({ aqm: readings }).findings.map(fromRule);
};

export const runAirMonitor = () =>
  track(
    "air",
    async () => {
      const serial = process.env.AQI_DEVICE_SERIAL;
      if (!process.env.AQI_EMAIL || !serial) return { skipped: "AQM not configured (AQI_EMAIL / AQI_DEVICE_SERIAL)" };
      const json = await aqiGet("GetAllUserDevices");
      const d = (json.data ?? []).find((x) => x.serialNo === serial);
      if (!d) throw new Error(`AQM device ${serial} is not on the aqi.in account`);
      const readings = airInputs(toSensorMap(d.realtime));
      const findings = airFindings(d, readings);
      const { fresh, changed } = await save(
        "air",
        { device: d.devicename, serialNo: d.serialNo, online: findings[0]?.key !== "air:offline", last_updated: d.last_updated, timeago: d.timeago, readings },
        findings,
      );
      return { findings: findings.length, fresh, changed };
    },
    (r) => r.skipped ?? `${r.findings} issue(s), ${r.fresh} new alert(s)`,
  );

// ── Worker Health (watch) ───────────────────────────────────────────────────

export const watchFindings = (w, now = Date.now()) => {
  const name = WORKER();
  if (w.minutes_since_sync === null) {
    return [{ key: "watch:nodata", severity: "medium", title: `No heart-rate data today from ${name}'s watch`, message: "Check the watch is worn and synced with the Garmin Connect app." }];
  }
  const f = [];
  const live = w.minutes_since_sync <= WATCH_STALE_MIN();
  if (!live) {
    f.push({ key: "watch:stale", severity: "medium", title: `${name}'s watch not synced for ${w.minutes_since_sync} min`, message: "Check the worker is safe and the phone with Garmin Connect is nearby with Bluetooth on." });
  }
  const spo2Fresh = w.spo2 !== null && w.spo2_at && now - new Date(w.spo2_at) <= SPO2_FRESH_MIN * 6e4;
  const worker = { name, heartRate: live ? w.heart_rate_recent : null, spo2: spo2Fresh ? w.spo2 : null };
  f.push(...scoreHealth({ workers: [worker] }).findings.map(fromRule));
  if (w.body_battery !== null && w.body_battery < 15) {
    f.push({ key: "watch:fatigue", severity: "medium", title: `${name} Body Battery ${w.body_battery}/100 (fatigue)`, message: "Very low energy reserve: rest before strenuous or hazardous work." });
  }
  if (w.stress_avg !== null && w.stress_avg > 50) {
    f.push({ key: "watch:stress", severity: "medium", title: `${name} high stress today (average ${w.stress_avg})`, message: "Sustained high stress: supervisor to check on the worker." });
  }
  return f;
};

export const runWatchMonitor = () =>
  track(
    "watch",
    async () => {
      if (!garminEnabled()) return { skipped: "Watch not configured (WATCH_API_KEY)" };
      const w = await fetchWatchSnapshot();
      const findings = watchFindings(w);
      const { fresh, changed } = await save("watch", { worker: WORKER(), ...w }, findings);
      return { hr: w.heart_rate, findings: findings.length, fresh, changed };
    },
    (r) => r.skipped ?? `HR ${r.hr ?? "-"} bpm, ${r.findings} issue(s), ${r.fresh} new alert(s)`,
  );

// ── PPE (drone images) ──────────────────────────────────────────────────────

/** Same rules as the app (drone_analysis_result.dart): compliance = helmet + vest; missing mask is a hazard tag. */
export const ppeFromRoboflow = (json) => {
  const block = Array.isArray(json?.outputs) && json.outputs.length ? (json.outputs[0].predictions ?? json.outputs[0]) : json;
  const preds = block?.predictions ?? [];
  const count = (c) => preds.filter((p) => String(p.class ?? "").toLowerCase() === c).length;
  const helmet = count("hardhat"), noHelmet = count("no-hardhat");
  const vest = count("safety vest"), noVest = count("no-safety vest");
  const noMask = count("no-mask");
  const workers = Math.max(count("person"), helmet + noHelmet, vest + noVest);
  const nonCompliant = Math.min(workers, Math.max(noHelmet, noVest));
  return {
    workers,
    compliant: workers - nonCompliant,
    compliance: workers ? Math.round(((workers - nonCompliant) / workers) * 100) : 100,
    missing: { helmet: noHelmet, vest: noVest, mask: noMask },
  };
};

export const ppeFindings = (p) => {
  const f = [];
  if (p.workers && p.compliance < 80) {
    f.push({ key: "ppe:compliance", severity: "high", title: `PPE compliance ${p.compliance}% (${p.workers - p.compliant} of ${p.workers} workers)`, message: "Stop work for the non-compliant workers until helmet and vest are worn." });
  }
  if (p.missing.helmet) f.push({ key: "ppe:helmet", severity: "high", title: `Missing helmet: ${p.missing.helmet} worker(s)`, message: "Helmets are mandatory in the work area." });
  if (p.missing.vest) f.push({ key: "ppe:vest", severity: "high", title: `Missing safety vest: ${p.missing.vest} worker(s)`, message: "High-visibility vests are mandatory near vehicles." });
  if (p.missing.mask) f.push({ key: "ppe:mask", severity: "medium", title: `Missing mask: ${p.missing.mask} worker(s)`, message: "Masks are needed in dusty areas." });
  return f;
};

/** Called after every drone PPE analysis (later: from the drone API poller). */
export const recordPpe = (roboflowJson) =>
  track(
    "ppe",
    async () => {
      const p = ppeFromRoboflow(roboflowJson);
      const findings = ppeFindings(p);
      const { fresh, changed } = await save("ppe", p, findings);
      if (changed) runCombined().catch((e) => console.error("Health Manager error:", e.message));
      return { ...p, fresh };
    },
    (r) => `${r.workers} worker(s), compliance ${r.compliance}%, ${r.fresh} new alert(s)`,
  );

// ── Combined (AI Health Manager) ────────────────────────────────────────────

/** Health Manager inputs from the latest snapshots (stale/offline data is left out). */
export const combinedInputs = (snaps) => {
  const air = snaps.air?.data;
  const w = snaps.watch?.data;
  const watchLive = w && w.minutes_since_sync !== null && w.minutes_since_sync <= WATCH_STALE_MIN();
  return {
    mine_name: MINE(),
    zone: "Live monitoring",
    aqm: air?.online ? air.readings : {},
    ppe: snaps.ppe ? { compliance: snaps.ppe.data.compliance } : {},
    workers: watchLive ? [{ name: w.worker, heartRate: w.heart_rate_recent, spo2: w.spo2 }] : [],
  };
};

export const loadSnapshots = async () =>
  Object.fromEntries((await MonitorSnapshotModel.find().lean()).map((s) => [s.kind, s]));

export const runCombined = async () => {
  const input = combinedInputs(await loadSnapshots());
  const result = await track("health", () => runHealthManager(input), (r) => `Live monitoring: ${r.level} (${r.score})`);
  await MonitorSnapshotModel.findOneAndUpdate(
    { kind: "combined" },
    { kind: "combined", mine_name: MINE(), data: result, findings: [], at: new Date() },
    { upsert: true },
  );
  return result;
};

/** One cycle of the scheduled monitors (timer in index.js); the AI summary is refreshed when findings change. */
export const runLiveCycle = async ({ force = false } = {}) => {
  const results = await Promise.allSettled([runAirMonitor(), runWatchMonitor()]);
  const changed = results.some((r) => r.status === "fulfilled" && r.value?.changed);
  if (changed || force || !(await MonitorSnapshotModel.exists({ kind: "combined" }))) await runCombined();
  return results.map((r) => (r.status === "fulfilled" ? r.value : { error: r.reason?.message }));
};
