import { Router } from "express";
import { get_live, run_now, get_watch } from "../../Controller/monitors.controller.js";

const monitors_router = Router();

monitors_router.route("/").get(get_live);
monitors_router.route("/run").post(run_now);
monitors_router.route("/watch").get(get_watch);

export default monitors_router;
