// Garmin Connect Personal API (read-only, only the key owner's account).
// Key: connect.garmin.com/app/settings/personalApiToken -> WATCH_API_KEY. Data appears after the watch syncs with the phone app.
// shortcut: one watch from env; per-worker keys need a Workers store (or Garmin's business Health API for many users).
const BASE = "https://personal.connectapi.garmin.com";
let token = null;
let tokenExp = 0;
let retryAfter = 0; // after a 429, wait before asking Garmin for a token again

export const garminEnabled = () => Boolean(process.env.WATCH_API_KEY);

const getToken = async () => {
  if (token && Date.now() < tokenExp - 3600e3) return token;
  if (Date.now() < retryAfter) throw new Error(`Garmin rate limit: retrying after ${new Date(retryAfter).toLocaleTimeString("en-IN", { timeZone: process.env.MINE_TZ || "Asia/Kolkata" })}`);
  const r = await fetch(`${BASE}/personalapitoken-service/personal-api/personal-api-key/token`, {
    method: "POST",
    headers: { Accept: "*/*", Authorization: `ApiKey ${process.env.WATCH_API_KEY}` },
  });
  const t = (await r.text()).trim();
  if (r.status === 429) {
    retryAfter = Date.now() + (Number(r.headers.get("retry-after")) * 1000 || 30 * 60e3);
    throw new Error("Garmin token request rate-limited (429): too many token requests, backing off");
  }
  if (!r.ok) throw new Error(`Garmin token request failed (${r.status})${r.status === 401 || r.status === 403 ? ": the personal API key may have expired" : ""}`);
  token = t;
  try {
    tokenExp = JSON.parse(Buffer.from(t.split(".")[1], "base64url")).exp * 1000;
  } catch {
    tokenExp = Date.now() + 12 * 3600e3;
  }
  return token;
};

export const garminGet = async (path) => {
  for (let attempt = 0; attempt < 2; attempt++) {
    const r = await fetch(BASE + path, { headers: { Accept: "application/json", Authorization: `Bearer ${await getToken()}` } });
    if (r.status === 401 && attempt === 0) {
      token = null;
      continue;
    }
    if (!r.ok) throw new Error(`Garmin ${path.split("?")[0]} failed (${r.status})`);
    return r.json();
  }
};

/** Calendar date at the mine (Garmin days follow the watch's local time). */
export const localDate = (d = new Date()) => d.toLocaleDateString("en-CA", { timeZone: process.env.MINE_TZ || "Asia/Kolkata" });

const gmt = (s) => (s ? new Date(`${s}Z`) : null);

/** Flatten Garmin daily responses into the latest watch readings. */
export const parseWatch = ({ hr, spo2, bb, sum }, now = Date.now()) => {
  const samples = (hr?.heartRateValues ?? []).filter((s) => Array.isArray(s) && s[1] != null);
  const last = samples.at(-1);
  const recent = samples.slice(-3).map((s) => s[1]).sort((a, b) => a - b);
  const bbReport = Array.isArray(bb) ? bb[0] : bb;
  const bbVals = (bbReport?.bodyBatteryValuesArray ?? []).filter((s) => Array.isArray(s) && s[1] != null);
  const day = sum?.data?.[0] ?? {};
  const stress = day.stress ?? {};
  return {
    heart_rate: last ? last[1] : null,
    heart_rate_recent: recent.length ? recent[Math.floor(recent.length / 2)] : null, // median of last 3 samples (~6 min)
    heart_rate_at: last ? new Date(last[0]) : null,
    resting_heart_rate: hr?.restingHeartRate ?? null,
    max_heart_rate_today: hr?.maxHeartRate ?? null,
    spo2: spo2?.latestSpO2 ?? null,
    spo2_at: gmt(spo2?.latestSpO2TimestampGMT),
    spo2_lowest_today: spo2?.lowestSpO2 ?? null,
    spo2_7day_avg: spo2?.lastSevenDaysAvgSpO2 ?? null, // context only: never use as a current reading
    body_battery: bbVals.at(-1)?.[1] ?? day.bodyBattery?.latestValue ?? null,
    respiration: day.respiration?.latestValue ?? null, // breaths per minute
    steps: day.movement?.steps?.value ?? null,
    stress_avg: stress.avgLevel ?? null,
    stress_max: stress.maxLevel ?? null,
    minutes_since_sync: last ? Math.round((now - last[0]) / 6e4) : null,
  };
};

export const fetchWatchSnapshot = async () => {
  const date = localDate();
  const [hr, spo2, bb, sum] = await Promise.all([
    garminGet(`/wellness-service/wellness/dailyHeartRate?date=${date}`),
    garminGet(`/wellness-service/wellness/daily/spo2acclimation/${date}`).catch(() => null),
    garminGet(`/wellness-service/wellness/bodyBattery/reports/daily?startDate=${date}&endDate=${date}`).catch(() => null),
    garminGet(`/usersummary-service/v2/dailysummaries?startDate=${date}&endDate=${date}`).catch(() => null),
  ]);
  return parseWatch({ hr, spo2, bb, sum });
};
