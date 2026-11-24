import ApiResponse from "../Utils/Apiresponse.js";
import { scoreHealth } from "../Services/health_manager.js";
import { loadSnapshots, combinedInputs, runLiveCycle, MINE, WORKER } from "../Services/live_monitors.js";
import { fetchWatchSnapshot, garminEnabled } from "../Utils/garmin.js";

const view = async () => {
  const snaps = await loadSnapshots();
  const pick = (k) => (snaps[k] ? { data: snaps[k].data, findings: snaps[k].findings, at: snaps[k].at } : null);
  const combined = snaps.combined?.data ?? scoreHealth(combinedInputs(snaps));
  return {
    mine_name: MINE(),
    configured: { air: Boolean(process.env.AQI_EMAIL && process.env.AQI_DEVICE_SERIAL), watch: garminEnabled() },
    air: pick("air"),
    watch: pick("watch"),
    ppe: pick("ppe"),
    combined: { ...combined, at: snaps.combined?.at ?? null },
  };
};

// GET /monitors -> latest result of the Air, Worker Health and PPE agents + the Health Manager's combined view
const get_live = async (req, res) => {
  try {
    return res.status(200).json(ApiResponse.success(await view()));
  } catch (error) {
    return res.status(500).json(ApiResponse.error(error.message, 500));
  }
};

// POST /monitors/run -> run the Air and Worker Health agents now and refresh the AI summary
const run_now = async (req, res) => {
  try {
    await runLiveCycle({ force: true });
    return res.status(200).json(ApiResponse.success(await view()));
  } catch (error) {
    return res.status(500).json(ApiResponse.error(error.message, 500));
  }
};

// GET /monitors/watch -> latest readings straight from the watch (health assessment "fetch from watch")
const get_watch = async (req, res) => {
  try {
    if (!garminEnabled()) return res.status(404).json(ApiResponse.error("No watch configured", 404));
    return res.status(200).json(ApiResponse.success({ worker: WORKER(), ...(await fetchWatchSnapshot()) }));
  } catch (error) {
    return res.status(502).json(ApiResponse.error(error.message, 502));
  }
};

export { get_live, run_now, get_watch };
