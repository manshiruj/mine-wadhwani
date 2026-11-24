import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mine_wadhwani/core/di/injection_container.dart';
import 'package:mine_wadhwani/core/error/exceptions.dart';
import 'package:mine_wadhwani/core/l10n/app_language.dart';
import 'package:mine_wadhwani/core/network/api_client.dart';
import 'package:mine_wadhwani/presentation/screens/agent/agent_widgets.dart';

const _levelColors = {
  'Low': Color(0xFF10B981),
  'Moderate': Color(0xFFD4A017),
  'High': Color(0xFFEA580C),
  'Critical': Color(0xFFDC2626),
};

/// Live monitoring: the Air Quality, Worker Health (watch) and PPE agents side by side,
/// plus the Health Manager's combined score and advice. Refreshes every 30 s.
class LiveMonitorScreen extends StatefulWidget {
  const LiveMonitorScreen({super.key});

  @override
  State<LiveMonitorScreen> createState() => _LiveMonitorScreenState();
}

class _LiveMonitorScreenState extends State<LiveMonitorScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _running = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool run = false}) async {
    try {
      final api = sl<ApiClient>();
      final res = run ? await api.post('/api/v1/monitors/run') : await api.get('/api/v1/monitors');
      if (mounted) setState(() => (_data = ((res.data as Map)['data'] as Map).cast<String, dynamic>(), _error = null));
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _runNow() async {
    setState(() => _running = true);
    await _load(run: true);
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      backgroundColor: kBg,
      appBar: agentAppBar(tr('live_monitoring'), actions: [
        IconButton(
          tooltip: tr('run_now'),
          onPressed: _running ? null : _runNow,
          icon: _running
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.play_arrow_rounded),
        ),
      ]),
      body: d == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : RefreshIndicator(
              onRefresh: _load,
              child: LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth >= 900;
                final cardW = wide ? (box.maxWidth - 32 - 24) / 3 : box.maxWidth - 32;
                return ListView(padding: const EdgeInsets.all(16), children: [
                  _combinedCard((d['combined'] as Map?)?.cast<String, dynamic>() ?? {}),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    SizedBox(width: cardW, child: _airCard(d)),
                    SizedBox(width: cardW, child: _watchCard(d)),
                    SizedBox(width: cardW, child: _ppeCard(d)),
                  ]),
                ]);
              }),
            ),
    );
  }

  Widget _combinedCard(Map<String, dynamic> c) {
    final level = c['level'] as String?;
    final color = _levelColors[level] ?? Colors.grey;
    final advice = ((c['advice'] as Map?) ?? {}).cast<String, dynamic>();
    final actions = ((advice['actions'] as List?) ?? []).cast<Map>();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDecoration(color),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          const Icon(Icons.health_and_safety_rounded, color: kPrimary),
          Text(tr('combined_health_risk'), style: const TextStyle(fontWeight: FontWeight.w800, color: kPrimary)),
          if (level != null) Chip2('${tr(level)} · ${c['score']}/100', color),
        ]),
        if ((advice['summary'] as String? ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(advice['summary'] as String),
        ],
        for (final a in actions.take(3))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Chip2('${a['urgency'] ?? ''}', a['urgency'] == 'immediate' ? severityColor('critical') : kPrimary),
              const SizedBox(width: 8),
              Expanded(child: Text('${a['action']}${a['owner'] != null ? ' (${a['owner']})' : ''}')),
            ]),
          ),
        if (c['at'] != null) ...[
          const SizedBox(height: 6),
          Text('${tr('updated')}: ${fmtDateTime(c['at'] as String?)}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ]),
    );
  }

  Widget _agentCard({
    required IconData icon,
    required String title,
    required Map<String, dynamic>? snap,
    required bool configured,
    required String notConfigured,
    required List<Widget> body,
  }) {
    final findings = ((snap?['findings'] as List?) ?? []).cast<Map>();
    final worst = findings.map((f) => f['severity'] as String?).fold<String?>(null,
        (w, s) => const ['medium', 'high', 'critical'].indexOf(s ?? '') > const ['medium', 'high', 'critical'].indexOf(w ?? '') ? s : w);
    final ok = snap != null && findings.isEmpty;
    final statusColor = worst != null ? severityColor(worst) : (ok ? const Color(0xFF10B981) : Colors.grey);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: cardDecoration(statusColor),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: kPrimary, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
          Chip2(worst != null ? tr(worst) : (ok ? tr('all_clear') : tr('waiting')), statusColor),
        ]),
        const SizedBox(height: 8),
        if (!configured)
          Text(notConfigured, style: TextStyle(color: Colors.grey.shade700))
        else if (snap == null)
          Text(tr('no_readings_yet'), style: TextStyle(color: Colors.grey.shade700))
        else ...[
          ...body,
          for (final f in findings)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: severityColor(f['severity'] as String?)),
                const SizedBox(width: 6),
                Expanded(child: Text('${f['title']}', style: const TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ),
          const SizedBox(height: 6),
          Text('${tr('updated')}: ${fmtDateTime(snap['at'] as String?)}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ],
      ]),
    );
  }

  Map<String, dynamic>? _snap(Map<String, dynamic> d, String k) => (d[k] as Map?)?.cast<String, dynamic>();
  Map<String, dynamic> _snapData(Map<String, dynamic>? s) => ((s?['data'] as Map?) ?? {}).cast<String, dynamic>();
  bool _configured(Map<String, dynamic> d, String k) => ((d['configured'] as Map?) ?? {})[k] == true;

  Widget _readings(Map<String, dynamic> values) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final e in values.entries)
          if (e.value != null) Chip2('${e.key}: ${e.value}', kPrimary),
      ]);

  Widget _airCard(Map<String, dynamic> d) {
    final s = _snap(d, 'air');
    final data = _snapData(s);
    return _agentCard(
      icon: Icons.air_rounded,
      title: tr('air_agent'),
      snap: s,
      configured: _configured(d, 'air'),
      notConfigured: tr('air_not_configured'),
      body: [
        Text('${data['device'] ?? ''} · ${data['online'] == true ? tr('online') : tr('offline')}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        if (data['online'] == true) _readings(((data['readings'] as Map?) ?? {}).cast<String, dynamic>()),
      ],
    );
  }

  Widget _watchCard(Map<String, dynamic> d) {
    final s = _snap(d, 'watch');
    final w = _snapData(s);
    return _agentCard(
      icon: Icons.watch_rounded,
      title: tr('watch_agent'),
      snap: s,
      configured: _configured(d, 'watch'),
      notConfigured: tr('watch_not_configured'),
      body: [
        Text('${w['worker'] ?? ''} · ${tr('last_sync')}: ${w['minutes_since_sync'] ?? '-'} min',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        _readings({
          '♥ ${tr('Heart Rate (bpm)')}': w['heart_rate'],
          tr('resting_hr'): w['resting_heart_rate'],
          tr('SpO2 (%)'): w['spo2'],
          'Body Battery': w['body_battery'],
          tr('stress_avg'): w['stress_avg'],
        }),
      ],
    );
  }

  Widget _ppeCard(Map<String, dynamic> d) {
    final s = _snap(d, 'ppe');
    final p = _snapData(s);
    return _agentCard(
      icon: Icons.engineering_rounded,
      title: tr('ppe_agent'),
      snap: s,
      configured: true,
      notConfigured: '',
      body: [
        Text(tr('ppe_agent_hint'), style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        const SizedBox(height: 6),
        _readings({tr('workers'): p['workers'], tr('PPE Compliance (%)'): p['compliance']}),
      ],
    );
  }
}
