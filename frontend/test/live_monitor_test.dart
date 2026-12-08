import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mine_wadhwani/core/di/injection_container.dart' as di;
import 'package:mine_wadhwani/core/l10n/app_language.dart';
import 'package:mine_wadhwani/core/network/api_client.dart';
import 'package:mine_wadhwani/presentation/screens/agent/live_monitor_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Returns a backend-shaped /monitors response (values from a live run against the real watch and AQM).
class FakeMonitorsApi extends ApiClient {
  FakeMonitorsApi(SharedPreferences p) : super(sharedPreferences: p);

  static final data = {
    'mine_name': 'Monitored site',
    'configured': {'air': true, 'watch': true},
    'air': {
      'data': {'device': 'AQM Pro', 'online': false, 'timeago': '6 days ago', 'readings': {'CO(ppm)': 1.3, 'PM25': 122}},
      'findings': [{'key': 'air:offline', 'severity': 'high', 'title': 'AQM device offline (last data 6 days ago)'}],
      'at': '2026-11-24T06:00:00Z',
    },
    'watch': {
      'data': {'worker': 'Worker 1', 'heart_rate': 82, 'resting_heart_rate': 67, 'spo2': null, 'body_battery': 52, 'stress_avg': 26, 'minutes_since_sync': 30},
      'findings': [],
      'at': '2026-11-24T06:00:00Z',
    },
    'ppe': {
      'data': {'workers': 2, 'compliant': 1, 'compliance': 50},
      'findings': [
        {'key': 'ppe:compliance', 'severity': 'high', 'title': 'PPE compliance 50% (1 of 2 workers)'},
        {'key': 'ppe:mask', 'severity': 'medium', 'title': 'Missing mask: 1 worker(s)'},
      ],
      'at': '2026-11-24T06:00:00Z',
    },
    'combined': {
      'score': 70,
      'level': 'High',
      'advice': {
        'summary': 'High risk mainly from low PPE compliance (50% vs 80% limit). Air quality is not being monitored because the AQM device is offline.',
        'actions': [
          {'action': 'Stop work for workers without helmet and vest until PPE is worn', 'owner': 'Shift Supervisor', 'urgency': 'immediate'},
          {'action': 'Restore the AQM device power and network', 'owner': 'Safety Officer', 'urgency': 'this shift'},
        ],
      },
      'at': '2026-11-24T06:00:00Z',
    },
  };

  @override
  Future<Response> get(String path, {Map<String, dynamic>? queryParameters}) async =>
      Response(requestOptions: RequestOptions(path: path), data: {'data': data});
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await di.init();
    di.sl.allowReassignment = true;
    di.sl.registerSingleton<ApiClient>(FakeMonitorsApi(di.sl<SharedPreferences>()));
  });

  const sizes = {'phone': Size(360, 740), 'phone landscape': Size(740, 360), 'tablet': Size(800, 1280), 'tablet landscape': Size(1280, 800)};
  for (final lang in ['en', 'hi']) {
    for (final s in sizes.entries) {
      testWidgets('Live monitoring shows the three agents ($lang, ${s.key})', (t) async {
        AppLanguage.current.value = lang;
        t.view.physicalSize = s.value;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final overflows = <String>[];
        final prev = FlutterError.onError;
        FlutterError.onError = (d) {
          if (d.exceptionAsString().contains('overflowed')) {
            overflows.add(d.exceptionAsString().split('\n').first);
          } else {
            prev?.call(d);
          }
        };
        await t.pumpWidget(const MaterialApp(home: LiveMonitorScreen()));
        await t.pump();
        await t.pump();
        // Cards further down a phone screen are only built once scrolled into view.
        await t.scrollUntilVisible(find.textContaining('PPE compliance 50%'), 300);
        FlutterError.onError = prev;

        expect(find.textContaining('PPE compliance 50%'), findsOneWidget);
        expect(find.text(tr('ppe_agent')), findsOneWidget);
        await t.scrollUntilVisible(find.textContaining('70/100'), -300);
        expect(find.textContaining('AQM device offline'), findsOneWidget);
        expect(overflows, isEmpty, reason: overflows.join('\n'));
        await t.pumpWidget(const SizedBox()); // stop the refresh timer
      });
    }
  }
}
