// // import 'dart:async';
// // import 'dart:convert';
// // import 'package:flutter/material.dart';
// // import 'package:webview_flutter/webview_flutter.dart';

// // /// In-app Surveyaan portal. Optionally auto-fills the login form if
// // /// [email] and [password] are supplied by the caller.
// // class SurveyaanWebViewPage extends StatefulWidget {
// //   final String? email;
// //   final String? password;

// //   const SurveyaanWebViewPage({super.key, this.email, this.password});

// //   @override
// //   State<SurveyaanWebViewPage> createState() => _SurveyaanWebViewPageState();
// // }

// // class _SurveyaanWebViewPageState extends State<SurveyaanWebViewPage> {
// //   static const _headerColor = Color(0xFF1F579C);
// //   static const _startUrl = 'https://app.surveyaan.com/dashBoard';

// //   late final WebViewController _controller;
// //   int _progress = 0;
// //   bool _hasError = false;
// //   Timer? _autofillTimer;

// //   @override
// //   void initState() {
// //     super.initState();
// //     _controller = WebViewController()
// //       ..setJavaScriptMode(JavaScriptMode.unrestricted)
// //       ..setNavigationDelegate(
// //         NavigationDelegate(
// //           onProgress: (p) => setState(() => _progress = p),
// //           onPageStarted: (_) => setState(() => _hasError = false),
// //           onPageFinished: (_) => _startAutofill(),
// //           onWebResourceError: (e) {
// //             if (e.isForMainFrame ?? true) setState(() => _hasError = true);
// //           },
// //         ),
// //       )
// //       ..loadRequest(Uri.parse(_startUrl));
// //   }

// //   @override
// //   void dispose() {
// //     _autofillTimer?.cancel();
// //     super.dispose();
// //   }

// //   /// The login form renders after page load (single-page app), so retry
// //   /// for a few seconds until the fields exist.
// //   void _startAutofill() {
// //     final email = widget.email;
// //     final password = widget.password;
// //     if (email == null || password == null) return;

// //     _autofillTimer?.cancel();
// //     int attempts = 0;
// //     _autofillTimer = Timer.periodic(const Duration(milliseconds: 500), (t) async {
// //       attempts++;
// //       if (attempts > 12) {
// //         t.cancel();
// //         return;
// //       }
// //       final js = '''
// // (function() {
// //   var e = document.querySelector('input[type="email"]');
// //   var p = document.querySelector('input[type="password"]');
// //   if (!e || !p) return false;
// //   function setVal(el, v) {
// //     var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
// //     setter.call(el, v);
// //     el.dispatchEvent(new Event('input', { bubbles: true }));
// //   }
// //   setVal(e, ${jsonEncode(email)});
// //   setVal(p, ${jsonEncode(password)});
// //   return true;
// // })();
// // ''';
// //       final result = await _controller.runJavaScriptReturningResult(js);
// //       if (result.toString() == 'true') t.cancel();
// //     });
// //   }

// //   @override
// //   Widget build(BuildContext context) {
// //     return PopScope(
// //       canPop: false,
// //       onPopInvokedWithResult: (didPop, _) async {
// //         if (didPop) return;
// //         if (await _controller.canGoBack()) {
// //           await _controller.goBack();
// //         } else if (context.mounted) {
// //           Navigator.of(context).pop();
// //         }
// //       },
// //       child: Scaffold(
// //         appBar: AppBar(
// //           backgroundColor: _headerColor,
// //           foregroundColor: Colors.white,
// //           elevation: 0,
// //           title: const Text(
// //             'Surveyaan',
// //             style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
// //           ),
// //           actions: [
// //             IconButton(
// //               icon: const Icon(Icons.refresh_rounded),
// //               onPressed: () => _controller.reload(),
// //             ),
// //             IconButton(
// //               icon: const Icon(Icons.close_rounded),
// //               onPressed: () => Navigator.of(context).pop(),
// //             ),
// //           ],
// //           bottom: _progress < 100
// //               ? PreferredSize(
// //                   preferredSize: const Size.fromHeight(3),
// //                   child: LinearProgressIndicator(
// //                     value: _progress / 100,
// //                     minHeight: 3,
// //                     backgroundColor: Colors.white24,
// //                     color: const Color(0xFF3DAA6E),
// //                   ),
// //                 )
// //               : null,
// //         ),
// //         body: _hasError
// //             ? Center(
// //                 child: Column(
// //                   mainAxisSize: MainAxisSize.min,
// //                   children: [
// //                     const Icon(Icons.wifi_off_rounded, size: 40, color: Colors.grey),
// //                     const SizedBox(height: 12),
// //                     const Text('Could not load Surveyaan. Check your internet connection.'),
// //                     const SizedBox(height: 12),
// //                     OutlinedButton(
// //                       onPressed: () {
// //                         setState(() => _hasError = false);
// //                         _controller.reload();
// //                       },
// //                       child: const Text('Retry'),
// //                     ),
// //                   ],
// //                 ),
// //               )
// //             : WebViewWidget(controller: _controller),
// //       ),
// //     );
// //   }
// // }

// import 'dart:async';
// import 'dart:convert';
// import 'dart:io';
// import 'dart:typed_data';
// import 'package:flutter/material.dart';
// import 'package:flutter_inappwebview/flutter_inappwebview.dart';

// /// In-app Surveyaan portal.
// /// - Auto-fills the login form when [email] and [password] are given
// ///   (fetch them from your backend; never hardcode them).
// /// - When the inspector downloads a JPG/PNG, the file is intercepted and
// ///   returned to the caller as Uint8List via Navigator.pop.
// class SurveyaanWebViewPage extends StatefulWidget {
//   final String? email;
//   final String? password;

//   const SurveyaanWebViewPage({super.key, this.email, this.password});

//   @override
//   State<SurveyaanWebViewPage> createState() => _SurveyaanWebViewPageState();
// }

// class _SurveyaanWebViewPageState extends State<SurveyaanWebViewPage> {
//   static const _headerColor = Color(0xFF1F579C);
//   static const _startUrl = 'https://app.surveyaan.com/dashBoard';

//   InAppWebViewController? _controller;
//   double _progress = 0;
//   bool _hasError = false;
//   bool _isDownloading = false;
//   Timer? _autofillTimer;

//   @override
//   void dispose() {
//     _autofillTimer?.cancel();
//     super.dispose();
//   }

//   /// The login form renders after page load (single-page app), so retry
//   /// for a few seconds until the fields exist.
//   void _startAutofill() {
//     final email = widget.email;
//     final password = widget.password;
//     if (email == null || password == null) return;

//     _autofillTimer?.cancel();
//     int attempts = 0;
//     _autofillTimer =
//         Timer.periodic(const Duration(milliseconds: 500), (t) async {
//       attempts++;
//       if (attempts > 12 || _controller == null) {
//         t.cancel();
//         return;
//       }
//       final js = '''
// (function() {
//   var e = document.querySelector('input[type="email"]');
//   var p = document.querySelector('input[type="password"]');
//   if (!e || !p) return false;
//   function setVal(el, v) {
//     var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
//     setter.call(el, v);
//     el.dispatchEvent(new Event('input', { bubbles: true }));
//   }
//   setVal(e, ${jsonEncode(email)});
//   setVal(p, ${jsonEncode(password)});
//   return true;
// })();
// ''';
//       final result = await _controller!.evaluateJavascript(source: js);
//       if (result == true) t.cancel();
//     });
//   }

//   bool _isImage(String? mime, String? name, String url) {
//     final m = (mime ?? '').toLowerCase();
//     if (m == 'image/jpeg' || m == 'image/png') return true;
//     final n = (name ?? url).toLowerCase().split('?').first;
//     return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png');
//   }

//   Future<Uint8List> _fetchBytes(Uri url) async {
//     final client = HttpClient();
//     try {
//       final req = await client.getUrl(url);
//       final res = await req.close();
//       if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
//       final builder = BytesBuilder(copy: false);
//       await for (final chunk in res) {
//         builder.add(chunk);
//       }
//       return builder.takeBytes();
//     } finally {
//       client.close();
//     }
//   }

//   Future<void> _onDownload(DownloadStartRequest req) async {
//     final messenger = ScaffoldMessenger.of(context);
//     final url = req.url.toString();

//     if (!_isImage(req.mimeType, req.suggestedFilename, url)) {
//       messenger.showSnackBar(const SnackBar(
//         content: Text('Only JPG/PNG images can be analysed. Export an image instead.'),
//       ));
//       return;
//     }
//     if (url.startsWith('blob:') || url.startsWith('data:')) {
//       messenger.showSnackBar(const SnackBar(
//         content: Text('This download type is not supported yet.'),
//       ));
//       return;
//     }

//     setState(() => _isDownloading = true);
//     try {
//       final bytes = await _fetchBytes(Uri.parse(url));
//       if (!mounted) return;
//       Navigator.of(context).pop(bytes); // hand the image back to Drone Sweep
//     } catch (_) {
//       if (!mounted) return;
//       setState(() => _isDownloading = false);
//       messenger.showSnackBar(const SnackBar(
//         content: Text('Download failed. Please try again.'),
//       ));
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     return PopScope(
//       canPop: false,
//       onPopInvokedWithResult: (didPop, _) async {
//         if (didPop) return;
//         final c = _controller;
//         if (c != null && await c.canGoBack()) {
//           await c.goBack();
//         } else if (context.mounted) {
//           Navigator.of(context).pop();
//         }
//       },
//       child: Scaffold(
//         appBar: AppBar(
//           backgroundColor: _headerColor,
//           foregroundColor: Colors.white,
//           elevation: 0,
//           title: const Text(
//             'Surveyaan',
//             style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
//           ),
//           actions: [
//             IconButton(
//               icon: const Icon(Icons.refresh_rounded),
//               onPressed: () => _controller?.reload(),
//             ),
//             IconButton(
//               icon: const Icon(Icons.close_rounded),
//               onPressed: () => Navigator.of(context).pop(),
//             ),
//           ],
//           bottom: _progress < 1
//               ? PreferredSize(
//                   preferredSize: const Size.fromHeight(3),
//                   child: LinearProgressIndicator(
//                     value: _progress,
//                     minHeight: 3,
//                     backgroundColor: Colors.white24,
//                     color: const Color(0xFF3DAA6E),
//                   ),
//                 )
//               : null,
//         ),
//         body: Stack(
//           fit: StackFit.expand,
//           children: [
//             if (_hasError)
//               Center(
//                 child: Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     const Icon(Icons.wifi_off_rounded, size: 40, color: Colors.grey),
//                     const SizedBox(height: 12),
//                     const Text('Could not load Surveyaan. Check your internet connection.'),
//                     const SizedBox(height: 12),
//                     OutlinedButton(
//                       onPressed: () {
//                         setState(() => _hasError = false);
//                         _controller?.reload();
//                       },
//                       child: const Text('Retry'),
//                     ),
//                   ],
//                 ),
//               )
//             else
//               InAppWebView(
//                 initialUrlRequest: URLRequest(url: WebUri(_startUrl)),
//                 initialSettings: InAppWebViewSettings(
//                   javaScriptEnabled: true,
//                   useOnDownloadStart: true,
//                 ),
//                 onWebViewCreated: (c) => _controller = c,
//                 onProgressChanged: (c, p) => setState(() => _progress = p / 100),
//                 onLoadStart: (c, u) => setState(() => _hasError = false),
//                 onLoadStop: (c, u) => _startAutofill(),
//                 onReceivedError: (c, request, error) {
//                   if (request.isForMainFrame ?? true) {
//                     setState(() => _hasError = true);
//                   }
//                 },
//                 onDownloadStartRequest: (c, req) => _onDownload(req),
//               ),
//             if (_isDownloading)
//               Container(
//                 color: Colors.black45,
//                 alignment: Alignment.center,
//                 child: const Column(
//                   mainAxisSize: MainAxisSize.min,
//                   children: [
//                     CircularProgressIndicator(color: Colors.white),
//                     SizedBox(height: 12),
//                     Text('Fetching image...', style: TextStyle(color: Colors.white)),
//                   ],
//                 ),
//               ),
//           ],
//         ),
//       ),
//     );
//   }
// }

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// In-app Surveyaan portal.
/// - Auto-fills the login form when [email] and [password] are given
///   (fetch them from your backend; never hardcode them).
/// - When the inspector downloads a JPG/PNG, the file is intercepted and
///   returned to the caller as Uint8List via Navigator.pop.
class SurveyaanWebViewPage extends StatefulWidget {
  final String? email;
  final String? password;

  const SurveyaanWebViewPage({super.key, this.email, this.password});

  @override
  State<SurveyaanWebViewPage> createState() => _SurveyaanWebViewPageState();
}

class _SurveyaanWebViewPageState extends State<SurveyaanWebViewPage> {
  static const _headerColor = Color(0xFF1F579C);
  static const _startUrl = 'https://app.surveyaan.com/dashBoard';

  InAppWebViewController? _controller;
  double _progress = 0;
  bool _hasError = false;
  bool _isDownloading = false;
  String _status = 'Creating WebView...';
  Timer? _autofillTimer;

  @override
  void dispose() {
    _autofillTimer?.cancel();
    super.dispose();
  }

  void _log(String msg) {
    debugPrint('[Surveyaan] $msg');
    if (kDebugMode && mounted) setState(() => _status = msg);
  }

  /// The login form renders after page load (single-page app), so retry
  /// for a few seconds until the fields exist.
  void _startAutofill() {
    final email = widget.email;
    final password = widget.password;
    if (email == null || password == null) return;

    _autofillTimer?.cancel();
    int attempts = 0;
    _autofillTimer =
        Timer.periodic(const Duration(milliseconds: 500), (t) async {
      attempts++;
      if (attempts > 12 || _controller == null) {
        t.cancel();
        return;
      }
      final js = '''
(function() {
  var e = document.querySelector('input[type="email"]');
  var p = document.querySelector('input[type="password"]');
  if (!e || !p) return false;
  function setVal(el, v) {
    var setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
    setter.call(el, v);
    el.dispatchEvent(new Event('input', { bubbles: true }));
  }
  setVal(e, ${jsonEncode(email)});
  setVal(p, ${jsonEncode(password)});
  return true;
})();
''';
      final result = await _controller!.evaluateJavascript(source: js);
      if (result == true) t.cancel();
    });
  }

  bool _isImage(String? mime, String? name, String url) {
    final m = (mime ?? '').toLowerCase();
    if (m == 'image/jpeg' || m == 'image/png') return true;
    final n = (name ?? url).toLowerCase().split('?').first;
    return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png');
  }

  Future<Uint8List> _fetchBytes(Uri url) async {
    final client = HttpClient();
    try {
      final req = await client.getUrl(url);
      final res = await req.close();
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final builder = BytesBuilder(copy: false);
      await for (final chunk in res) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      client.close();
    }
  }

  Future<void> _onDownload(DownloadStartRequest req) async {
    final messenger = ScaffoldMessenger.of(context);
    final url = req.url.toString();
    _log('Download requested: ${req.mimeType} $url');

    if (!_isImage(req.mimeType, req.suggestedFilename, url)) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Only JPG/PNG images can be analysed. Export an image instead.'),
      ));
      return;
    }
    if (url.startsWith('blob:') || url.startsWith('data:')) {
      messenger.showSnackBar(const SnackBar(
        content: Text('This download type is not supported yet.'),
      ));
      return;
    }

    setState(() => _isDownloading = true);
    try {
      final bytes = await _fetchBytes(Uri.parse(url));
      if (!mounted) return;
      Navigator.of(context).pop(bytes); // hand the image back to Drone Sweep
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDownloading = false);
      messenger.showSnackBar(const SnackBar(
        content: Text('Download failed. Please try again.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final c = _controller;
        if (c != null && await c.canGoBack()) {
          await c.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: _headerColor,
          foregroundColor: Colors.white,
          elevation: 0,
          title: const Text(
            'Surveyaan',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              onPressed: () => _controller?.reload(),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
          bottom: _progress < 1
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 3,
                    backgroundColor: Colors.white24,
                    color: const Color(0xFF3DAA6E),
                  ),
                )
              : null,
        ),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_hasError)
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off_rounded, size: 40, color: Colors.grey),
                          const SizedBox(height: 12),
                          const Text('Could not load Surveyaan. Check your internet connection.'),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () {
                              setState(() => _hasError = false);
                              _controller?.reload();
                            },
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    )
                  else
                    InAppWebView(
                      initialUrlRequest: URLRequest(url: WebUri(_startUrl)),
                      initialSettings: InAppWebViewSettings(
                        javaScriptEnabled: true,
                        domStorageEnabled: true,
                        databaseEnabled: true,
                        thirdPartyCookiesEnabled: true,
                        useOnDownloadStart: true,
                        supportZoom: false,
                      ),
                      onWebViewCreated: (c) {
                        _controller = c;
                        _log('WebView created, loading $_startUrl');
                      },
                      onProgressChanged: (c, p) =>
                          setState(() => _progress = p / 100),
                      onLoadStart: (c, u) {
                        _hasError = false;
                        _log('Load start: $u');
                      },
                      onLoadStop: (c, u) {
                        _log('Load stop: $u');
                        _startAutofill();
                      },
                      onReceivedError: (c, request, error) {
                        _log('ERROR ${error.type}: ${error.description} (${request.url})');
                        if (request.isForMainFrame ?? true) {
                          setState(() => _hasError = true);
                        }
                      },
                      onReceivedHttpError: (c, request, response) {
                        _log('HTTP ${response.statusCode}: ${request.url}');
                      },
                      onConsoleMessage: (c, msg) {
                        debugPrint('[Surveyaan console] ${msg.message}');
                      },
                      onDownloadStartRequest: (c, req) => _onDownload(req),
                    ),
                  if (_isDownloading)
                    Container(
                      color: Colors.black45,
                      alignment: Alignment.center,
                      child: const Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: Colors.white),
                          SizedBox(height: 12),
                          Text('Fetching image...', style: TextStyle(color: Colors.white)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            // Debug-only status line (not shown in release builds).
            if (kDebugMode)
              Container(
                width: double.infinity,
                color: Colors.black87,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(
                  _status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }
}