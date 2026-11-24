import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:mine_wadhwani/core/di/injection_container.dart';
import 'package:mine_wadhwani/core/error/exceptions.dart';
import 'package:mine_wadhwani/core/l10n/app_language.dart';
import 'package:mine_wadhwani/core/network/api_client.dart';
import 'package:mine_wadhwani/presentation/screens/agent/agent_widgets.dart';
import 'package:mine_wadhwani/presentation/screens/report/site_report_pdf.dart';
import 'package:printing/printing.dart';

/// On-demand site report: the Report Agent collects every agent's latest output; shown as a PDF to download/share.
class SiteReportScreen extends StatefulWidget {
  const SiteReportScreen({super.key});

  @override
  State<SiteReportScreen> createState() => _SiteReportScreenState();
}

class _SiteReportScreenState extends State<SiteReportScreen> {
  Uint8List? _pdf;
  String? _error;

  String get _fileName {
    final d = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return 'site_report_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}.pdf';
  }

  @override
  void initState() {
    super.initState();
    _generate();
  }

  Future<void> _generate() async {
    setState(() => (_pdf = null, _error = null));
    try {
      final res = await sl<ApiClient>().get('/api/v1/reports/site');
      final report = ((res.data as Map)['data'] as Map).cast<String, dynamic>();
      final bytes = await buildSiteReportPdf(report);
      if (mounted) setState(() => _pdf = bytes);
    } on ServerException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pdf = _pdf;
    return Scaffold(
      backgroundColor: kBg,
      appBar: agentAppBar(tr('site_report'), actions: [
        IconButton(tooltip: tr('regenerate'), onPressed: _generate, icon: const Icon(Icons.refresh)),
        IconButton(
          tooltip: tr('download_pdf'),
          onPressed: pdf == null ? null : () => Printing.sharePdf(bytes: pdf, filename: _fileName),
          icon: const Icon(Icons.download_rounded),
        ),
      ]),
      body: pdf != null
          ? PdfPreview(
              build: (_) async => pdf,
              pdfFileName: _fileName,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: _error != null
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        OutlinedButton(onPressed: _generate, child: Text(tr('retry'))),
                      ])
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 12),
                        Text(tr('report_collecting'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
                      ]),
              ),
            ),
    );
  }
}
