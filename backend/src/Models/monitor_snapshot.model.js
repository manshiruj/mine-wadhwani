import mongoose from "mongoose";

// Latest state of each live monitor agent (air, health/watch, ppe, combined). The previous findings
// are kept so an alert is raised only when a problem is new or gets worse.
const MonitorSnapshotSchema = new mongoose.Schema(
  {
    kind: { type: String, enum: ["air", "watch", "ppe", "combined"], required: true, unique: true },
    mine_name: String,
    data: mongoose.Schema.Types.Mixed,
    findings: [{ _id: false, key: String, severity: String, title: String, message: String }],
    at: Date,
  },
  { timestamps: true },
);

export const MonitorSnapshotModel = mongoose.model("MonitorSnapshot", MonitorSnapshotSchema);
export default MonitorSnapshotModel;
