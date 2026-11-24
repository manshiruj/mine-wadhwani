import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_wadhwani/presentation/screens/report/site_report_pdf.dart';

void main() {
  final full = <String, dynamic>{
    'generated_at': '2026-11-24T06:00:00Z',
    'mine_name': 'All mines',
    'executive': {
      'overall_status': 'Action required',
      'summary': 'High‑severity gradient issue (1 in 12) and PPE compliance 50% — CO₂ ≥ limit.',
      'major_actions': [
        {'priority': 'immediate', 'action': 'Regrade haul road at km 2', 'owner': 'Mine Manager'},
        {'priority': 'this shift', 'action': 'Stop work for non‑compliant workers', 'owner': 'Shift Supervisor'},
      ],
      'ai_generated': true,
    },
    'air': {
      'data': {'device': 'AQM Pro', 'online': false, 'timeago': '6 days ago', 'readings': {'CO(ppm)': 1.3}},
      'findings': [{'key': 'air:offline', 'severity': 'high', 'title': 'AQM device offline', 'message': 'Check power.'}],
      'at': '2026-11-24T06:00:00Z',
    },
    'watch': {'data': {'worker': 'Worker 1', 'heart_rate': 82, 'spo2': null, 'minutes_since_sync': 12}, 'findings': [], 'at': '2026-11-24T06:00:00Z'},
    'ppe': {
      'data': {'workers': 2, 'compliance': 50},
      'findings': [{'key': 'ppe:compliance', 'severity': 'high', 'title': 'PPE compliance 50%', 'message': 'Stop work.'}],
      'at': '2026-11-24T06:00:00Z',
    },
    'combined': {'score': 70, 'level': 'High', 'advice': {'summary': 'High risk from PPE.'}},
    'last_inspection': {
      'mine_name': 'Jharia', 'area': 'Haul Road', 'type': 'Haul Road', 'shift': 1, 'date': '2026-11-24T05:00:00Z',
      'yes': 1, 'no': 2, 'na': 0, 'compliance': 33,
      'non_compliant': [{'code': 'Q1', 'question': 'Is the haul road gradient within 1 in 16?', 'comment': '1 in 12 near km 2'}],
      'observations': 'Dust heavy near pit exit',
    },
    'week': {'inspections': 1, 'avg_compliance': 33},
    'handover': {'area': 'Haul Road', 'from_shift': 1, 'to_shift': 2, 'summary': 'Gradient and dust issues.', 'critical': ['Gradient 1 in 12'], 'watch_next': ['Sprinkler'], 'acknowledged': false},
    'actions': {
      'open': 1, 'overdue': 1, 'by_severity': {'critical': 0, 'high': 1, 'medium': 0, 'low': 0},
      'top': [{'severity': 'high', 'area': 'Haul Road', 'action': 'Regrade haul road', 'owner': 'Mine Manager', 'dueAt': '2026-11-24T05:00:00Z', 'overdue': true}],
    },
    'risk_monitor': [{'zone': 'Pile A', 'level': 'High', 'grade': 3, 'risk_index': 60, 'summary': 'Coal at 105 °C.'}],
    'health_assessment': {'zone': 'Pit 1', 'level': 'Moderate', 'score': 40, 'summary': 'Dust slightly high.', 'at': '2026-11-23T10:00:00Z'},
    'alerts_24h': {'total': 1, 'by_severity': {'critical': 0, 'high': 1, 'medium': 0, 'low': 0}, 'recent': [{'type': 'ppe', 'severity': 'high', 'title': 'PPE 50%', 'at': '2026-11-24T06:00:00Z'}]},
  };

  test('site report PDF builds from a full report', () async {
    final bytes = await buildSiteReportPdf(full);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(3000));
    const out = String.fromEnvironment('PDF_OUT');
    if (out.isNotEmpty) File(out).writeAsBytesSync(bytes);
  });

  test('site report PDF builds when no agent has data yet', () async {
    final bytes = await buildSiteReportPdf({'mine_name': 'All mines', 'executive': {'overall_status': 'Normal', 'summary': 'No data.'}, 'actions': {}, 'alerts_24h': {}});
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('pdfSafe maps characters the PDF font lacks', () {
    expect(pdfSafe('CO₂ ≥ 50 — non‑compliant'), 'CO2 >= 50 - non-compliant');
    expect(pdfSafe('105 °C, µg/m³'), '105 °C, µg/m³');
    expect(pdfSafe('जोखिम'), '?????');
  });
}
