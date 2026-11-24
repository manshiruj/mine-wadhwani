import ApiResponse from "../Utils/Apiresponse.js";
import { buildReport } from "../Services/site_report.js";
import { track } from "../Services/agent_registry.js";
import { mineScope } from "../Utils/mine_scope.js";

// GET /reports/site?mine_name= -> everything the agents know right now, plus an AI executive summary.
// English only: the PDF uses a Latin font (Devanagari needs shaping the PDF library does not do).
const site_report = async (req, res) => {
  try {
    const scope = await mineScope(req);
    const report = await track("report", () => buildReport(scope, "English"), (r) => `${r.mine_name}: ${r.executive.overall_status}`);
    return res.status(200).json(ApiResponse.success(report));
  } catch (error) {
    return res.status(500).json(ApiResponse.error(error.message, 500));
  }
};

export { site_report };
