import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../host/theme.dart';

/// In-app Flutterwave payment browser (build167/v0.3.57).
/// The student never leaves MiddleSchools: Flutterwave opens in
/// this window, and its redirect back to
/// middleschools.pages.dev/?verified=return or ?promote=return is
/// intercepted here instead of loading the web app. The window
/// closes by itself and returns the outcome; the caller then
/// confirms with the backend, which re-verifies the exact tx_ref
/// with Flutterwave before Premium/Promote activates. A cancelled
/// or closed payment returns unverified - no charge, no badge,
/// and the saved tx_ref recovery (Check payment) still works if
/// the student actually paid.

class PaymentReturn {
  final String status; // successful | cancelled | closed
  final String txRef;
  const PaymentReturn(this.status, this.txRef);
  bool get cancelled => status == 'cancelled';
}

/// Pure redirect parser, unit tested. Returns null for ordinary
/// Flutterwave/bank pages that must keep loading in the window.
PaymentReturn? paymentReturnFromUrl(String url) {
  final u = Uri.tryParse(url);
  if (u == null) return null;
  final isReturn = u.host == 'middleschools.pages.dev' &&
      (u.queryParameters.containsKey('verified') ||
          u.queryParameters.containsKey('promote'));
  if (!isReturn) return null;
  final raw = (u.queryParameters['status'] ?? '').toLowerCase();
  final status = raw == 'cancelled' || raw == 'canceled'
      ? 'cancelled'
      : raw == 'successful' || raw == 'completed'
          ? 'successful'
          : 'closed';
  return PaymentReturn(status, u.queryParameters['tx_ref'] ?? '');
}

class PaymentBrowserScreen extends StatefulWidget {
  final String link;
  final String title;
  const PaymentBrowserScreen(
      {super.key, required this.link, required this.title});
  @override
  State<PaymentBrowserScreen> createState() => _PaymentBrowserScreenState();
}

class _PaymentBrowserScreenState extends State<PaymentBrowserScreen> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _done = false;

  void _finish(PaymentReturn r) {
    if (_done || !mounted) return;
    _done = true;
    Navigator.pop(context, r);
  }

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onNavigationRequest: (req) {
          final ret = paymentReturnFromUrl(req.url);
          if (ret != null) {
            _finish(ret);
            return NavigationDecision.prevent;
          }
          final scheme = Uri.tryParse(req.url)?.scheme ?? '';
          if (scheme != 'http' && scheme != 'https') {
            // Bank app / USSD deep link: hand to the phone, keep
            // the payment window open for the return.
            launchUrl(Uri.parse(req.url),
                mode: LaunchMode.externalApplication);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ))
      ..loadRequest(Uri.parse(widget.link));
  }

  @override
  Widget build(BuildContext c) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _finish(const PaymentReturn('closed', ''));
        },
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: MsColors.white,
            foregroundColor: MsColors.black,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Close payment',
              onPressed: () =>
                  _finish(const PaymentReturn('cancelled', '')),
            ),
            title: Text(widget.title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w900)),
          ),
          body: Column(children: [
            if (_progress < 100)
              LinearProgressIndicator(
                  value: _progress / 100, color: MsColors.yellow),
            Expanded(child: WebViewWidget(controller: _controller)),
          ]),
        ),
      );
}

/// Opens Flutterwave inside the app and returns the outcome.
Future<PaymentReturn> openPaymentBrowser(
    BuildContext c, String link, String title) async {
  final r = await Navigator.push<PaymentReturn>(
      c,
      MaterialPageRoute(
          builder: (_) =>
              PaymentBrowserScreen(link: link, title: title)));
  return r ?? const PaymentReturn('closed', '');
}
