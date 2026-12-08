import { Router } from "express";
import { site_report } from "../../Controller/report.controller.js";

const report_router = Router();

report_router.route("/site").get(site_report);

export default report_router;
