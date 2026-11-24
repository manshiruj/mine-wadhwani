// Report Agent: collects the latest output of every agent into one site report (the app renders it as a PDF).
import QuestionModel from "../Models/form_data.model.js";
import HandoverModel from "../Models/handover.model.js";
import CorrectiveActionModel from "../Models/corrective_action.model.js";
import AlertModel from "../Models/alert.model.js";
import HealthRecordModel from "../Models/health_record.model.js";
import { RiskAssessmentModel } from "../Models/risk_monitor.model.js";
import { loadSnapshots, MINE } from "./live_monitors.js";
import { chatJSON } from "../Utils/llm.js";

const RANK = { critical: 0, high: 1, medium: 2, low: 3 };
const DAY = 24 * 3600e3;

/** YES / NO / NA counts and compliance % = YES / (YES + NO). */
export const inspectionStats = (checklist = []) => {
  const c = { YES: 0, NO: 0, NA: 0 };
  for (const q of checklist) {
    const a = String(q.answer ?? "").toUpperCase();
    if (a in c) c[a]++;
  }
  const answered = c.YES + c.NO;
  return { yes: c.YES, no: c.NO, na: c.NA, compliance: answered ? Math.round((c.YES / answered) * 100) : null };
};

/** Major actions from the data alone (used when the AI is unavailable, and always checked against). */
export const ruleActions = (r) => {
  const out = [];
  for (const a of r.actions.overdue_items) out.push({ priority: "immediate", action: `Overdue: ${a.action || a.questionText} (${a.area ?? ""}, owner ${a.owner ?? "-"})` });
  for (const f of r.live_findings.filter((x) => x.severity === "critical")) out.push({ priority: "immediate", action: `${f.title}: ${f.message}` });
  for (const z of r.risk_monitor.filter((x) => x.grade >= 3)) out.push({ priority: "immediate", action: `Heating risk ${z.level} at ${z.zone}: inspect and follow the site procedure.` });
  for (const f of r.live_findings.filter((x) => x.severity === "high")) out.push({ priority: "this shift", action: `${f.title}: ${f.message}` });
  if (r.handover && !r.handover.acknowledged) out.push({ priority: "this shift", action: "Latest shift handover has not been signed by the incoming supervisor." });
  return out.slice(0, 10);
};

export const buildReport = async (scope = {}, language = "English") => {
  const since = new Date(Date.now() - 7 * DAY);
  const now = new Date();
  const [lastInsp, weekInsp, handover, openActions, alerts, health, riskDocs, snaps] = await Promise.all([
    QuestionModel.findOne({ ...scope, completed: true }).sort({ date: -1, createdAt: -1 }).select("-signature").lean(),
    QuestionModel.find({ ...scope, completed: true, date: { $gte: since } }).select("checklistData.answer").lean(),
    HandoverModel.findOne(scope).sort({ createdAt: -1 }).select("-ackSignature").lean(),
    CorrectiveActionModel.find({ ...scope, status: "open" }).select("mine_name area severity questionText issue action owner dueAt escalated").lean(),
    AlertModel.find({ ...scope, createdAt: { $gte: new Date(Date.now() - DAY) } }).sort({ createdAt: -1 }).select("type severity title createdAt").lean(),
    HealthRecordModel.findOne(scope).sort({ createdAt: -1 }).lean(),
    RiskAssessmentModel.aggregate([
      { $match: scope },
      { $sort: { createdAt: -1 } },
      { $group: { _id: "$monitor", doc: { $first: "$$ROOT" } } },
    ]),
    // Live monitors belong to one site (MONITOR_MINE_NAME); include them unless another mine was asked for.
    !scope.mine_name || scope.mine_name === MINE() ? loadSnapshots() : {},
  ]);

  const weekStats = weekInsp.map((q) => inspectionStats(q.checklistData)).filter((s) => s.compliance !== null);
  const sevCount = (list) => Object.fromEntries(["critical", "high", "medium", "low"].map((s) => [s, list.filter((x) => x.severity === s).length]));
  const overdue = openActions.filter((a) => a.dueAt && a.dueAt < now);
  const byUrgency = (a, b) => (RANK[a.severity] ?? 9) - (RANK[b.severity] ?? 9) || new Date(a.dueAt) - new Date(b.dueAt);
  const live = (k) => (snaps[k] ? { data: snaps[k].data, findings: snaps[k].findings, at: snaps[k].at } : null);

  const r = {
    generated_at: now,
    mine_name: scope.mine_name ?? "All mines",
    last_inspection: lastInsp && {
      mine_name: lastInsp.mine_name,
      area: lastInsp.area,
      type: lastInsp.Inspection_type,
      shift: lastInsp.shift,
      date: lastInsp.date,
      ...inspectionStats(lastInsp.checklistData),
      non_compliant: (lastInsp.checklistData ?? [])
        .filter((q) => String(q.answer).toUpperCase() === "NO")
        .slice(0, 12)
        .map((q) => ({ code: q.questionCode, question: q.questionText, comment: q.comment || "" })),
      observations: lastInsp.observations || "",
    },
    week: {
      inspections: weekInsp.length,
      avg_compliance: weekStats.length ? Math.round(weekStats.reduce((s, x) => s + x.compliance, 0) / weekStats.length) : null,
    },
    handover: handover && {
      area: handover.area,
      from_shift: handover.fromShift,
      to_shift: handover.toShift,
      date: handover.date,
      summary: handover.summary,
      critical: handover.critical ?? [],
      watch_next: handover.watchNext ?? [],
      acknowledged: handover.acknowledged,
      ack_name: handover.ackName,
    },
    actions: {
      open: openActions.length,
      overdue: overdue.length,
      by_severity: sevCount(openActions),
      top: [...openActions].sort(byUrgency).slice(0, 10).map((a) => ({ ...a, _id: undefined, overdue: Boolean(a.dueAt && a.dueAt < now) })),
      overdue_items: overdue.sort(byUrgency).slice(0, 5),
    },
    air: live("air"),
    watch: live("watch"),
    ppe: live("ppe"),
    combined: snaps.combined?.data ?? null,
    health_assessment: health && { area: health.area, zone: health.zone, score: health.score, level: health.level, summary: health.advice?.summary ?? "", at: health.createdAt },
    risk_monitor: riskDocs.map(({ doc }) => ({ zone: doc.zone, mine_name: doc.mine_name, level: doc.level, grade: doc.grade, risk_index: doc.risk_index, summary: doc.explanation?.summary ?? "", at: doc.createdAt })),
    alerts_24h: { total: alerts.length, by_severity: sevCount(alerts), recent: alerts.slice(0, 8).map((a) => ({ type: a.type, severity: a.severity, title: a.title, at: a.createdAt })) },
  };
  r.live_findings = ["air", "watch", "ppe"].flatMap((k) => (r[k]?.findings ?? []).map((f) => ({ ...f, source: k })));

  const fallback = ruleActions(r);
  const ai = await chatJSON(
    `You write the executive summary of a mine safety site report for the mine manager. Use ONLY the JSON data given; never invent readings, limits or regulations; do not downgrade any finding. Missing sections mean "no data", not "safe".
Return JSON: {"overall_status": "Normal"|"Attention"|"Action required", "summary": string (3-4 sentences), "major_actions": [{"priority": "immediate"|"this shift"|"routine", "action": string, "owner": string}] (max 8, most urgent first)}. Write in ${language}.`,
    { ...r, live_findings: r.live_findings, rule_based_actions: fallback },
    { maxTokens: 1500 },
  );
  const critical = fallback.some((a) => a.priority === "immediate");
  r.executive =
    ai && typeof ai.summary === "string"
      ? { ...ai, major_actions: (ai.major_actions ?? []).slice(0, 8), ai_generated: true }
      : {
          overall_status: critical ? "Action required" : fallback.length ? "Attention" : "Normal",
          summary: `${r.actions.open} open corrective action(s), ${r.actions.overdue} overdue; ${r.alerts_24h.total} alert(s) in the last 24 h.`,
          major_actions: fallback,
          ai_generated: false,
        };
  // Safety check: an immediate rule-based action can never be reported as "Normal".
  if (critical && r.executive.overall_status === "Normal") r.executive.overall_status = "Action required";
  delete r.actions.overdue_items;
  return r;
};
