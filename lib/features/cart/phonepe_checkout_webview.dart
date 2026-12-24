import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/services/api_service.dart';
import '../../core/theme.dart';
import '../../core/widgets/circle_action_button.dart';

/// In-app PhonePe checkout WebView that intercepts the configured [redirectUrl]
/// (e.g. `https://medplatform.in/payment-status`) before it loads, pops back
/// immediately, and hands off to backend payment verification.
class PhonePeCheckoutWebView extends StatefulWidget {
  const PhonePeCheckoutWebView({
    super.key,
    required this.paymentUrl,
    required this.redirectUrl,
    this.orderCode,
  });

  final String paymentUrl;
  final String redirectUrl;
  final String? orderCode;

  @override
  State<PhonePeCheckoutWebView> createState() => _PhonePeCheckoutWebViewState();
}

class _PhonePeCheckoutWebViewState extends State<PhonePeCheckoutWebView> {
  late final WebViewController _controller;
  late final Uri? _redirectUri;
  int _progress = 0;
  bool _didInterceptRedirect = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _redirectUri = Uri.tryParse(widget.redirectUrl.trim());
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress);
          },
          onPageStarted: (_) {
            if (!mounted) return;
            if (_loadError != null) {
              setState(() => _loadError = null);
            }
          },
          onUrlChange: (change) {
            final url = change.url;
            if (url != null && _isRedirectCallback(url)) {
              _completeAndPop();
            }
          },
          onWebResourceError: (error) {
            if (!mounted || _didInterceptRedirect) return;
            if (error.isForMainFrame ?? true) {
              setState(() {
                _loadError = error.description.isNotEmpty
                    ? error.description
                    : 'Failed to load PhonePe checkout.';
              });
            }
          },
          onNavigationRequest: (request) {
            if (_isRedirectCallback(request.url)) {
              _completeAndPop();
              return NavigationDecision.prevent;
            }

            final uri = Uri.tryParse(request.url);
            if (uri != null &&
                uri.scheme.isNotEmpty &&
                uri.scheme != 'http' &&
                uri.scheme != 'https' &&
                uri.scheme != 'about' &&
                uri.scheme != 'blob' &&
                uri.scheme != 'data') {
              _launchExternalScheme(uri);
              return NavigationDecision.prevent;
            }

            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.paymentUrl));
  }

  bool _isRedirectCallback(String rawUrl) {
    final target = Uri.tryParse(rawUrl.trim());
    if (target == null) return false;

    final expected = _redirectUri;
    if (expected != null &&
        target.host.toLowerCase() == expected.host.toLowerCase() &&
        target.path == expected.path) {
      return true;
    }

    // Also intercept any fallback redirect back to medplatform.in so the
    // external fallback webpage never flashes inside the WebView.
    return ApiService.isTrustedPaymentRedirectUrl(rawUrl);
  }

  void _completeAndPop() {
    if (_didInterceptRedirect || !mounted) return;
    _didInterceptRedirect = true;
    Navigator.of(context).pop(true);
  }

  Future<void> _launchExternalScheme(Uri uri) async {
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = (widget.orderCode != null && widget.orderCode!.isNotEmpty)
        ? 'Order #${widget.orderCode}'
        : null;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: AppTheme.text,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Center(
            child: CircleActionButton(
              icon: Icons.close_rounded,
              tooltip: 'Close checkout',
              size: 36,
              iconSize: 18,
              backgroundColor: const Color(0xFFF1F5F9),
              onTap: () => Navigator.of(context).pop(false),
            ),
          ),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Complete Payment',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.mutedText,
                ),
              ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _progress < 100
              ? LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 3,
                  color: AppTheme.primary,
                  backgroundColor: AppTheme.primaryContainer,
                )
              : const SizedBox(height: 3),
        ),
      ),
      body: _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.wifi_off_rounded,
                      size: 48,
                      color: AppTheme.mutedText,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: AppTheme.text,
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() => _loadError = null);
                        _controller.loadRequest(Uri.parse(widget.paymentUrl));
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          : WebViewWidget(controller: _controller),
    );
  }
}
