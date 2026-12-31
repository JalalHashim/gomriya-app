import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

const _plum = Color(0xFF5C2440);
const _cream = Color(0xFFFBF6EF);
const _muted = Color(0xFF856C69);

/// Builds the SHEIN Saudi URL to open for a pasted link or short code.
String? sheinUrlFor(String rawInput) {
  final raw = rawInput.trim();
  final link = RegExp(r'https?://[^\s]+').firstMatch(raw)?.group(0);
  if (link != null) {
    final goodsId = goodsIdOf(link);
    if (goodsId != null) {
      return 'https://m.shein.com/sa/product-p-$goodsId.html';
    }
    return link;
  }
  final code = RegExp(r'\b[A-Za-z0-9]{6,10}\b').firstMatch(raw)?.group(0);
  if (code != null) return 'https://m.shein.com/sa/search/$code';
  return null;
}

String? goodsIdOf(String s) =>
    RegExp(r'product-p-(\d+)').firstMatch(s)?.group(1) ??
    RegExp(r'[?&]goods_id=(\d+)').firstMatch(s)?.group(1) ??
    RegExp(r'goods_id["\x27:\s]+(\d{6,})').firstMatch(s)?.group(1);

const _extractJs = r'''
(() => {
  const meta = (p) => {
    const el = document.querySelector('meta[property="' + p + '"],meta[name="' + p + '"]');
    return el ? (el.getAttribute('content') || '') : '';
  };
  const html = document.documentElement ? document.documentElement.innerHTML : '';
  const pick = (re) => { const m = html.match(re); return m ? m[1] : ''; };
  let title = meta('og:title') || pick(/"goods_name"\s*:\s*"([^"]+)"/) || document.title || '';
  title = title.replace(/\s*\|\s*SHEIN.*$/i, '').trim();
  let image = meta('og:image') || pick(/"goods_img"\s*:\s*"([^"]+)"/);
  if (image.startsWith('//')) image = 'https:' + image;
  const price = meta('product:price:amount') ||
    pick(/"salePrice"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/) ||
    pick(/"retail_price"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/) ||
    pick(/"price"\s*:\s*"?([\d]+\.[\d]{2})"?/);
  const sizeSet = new Set();
  const sizeRe = /"attr_value_name"\s*:\s*"(XS|S|M|L|XL|2XL|3XL|4XL|5XL)"/g;
  let sm; while ((sm = sizeRe.exec(html)) !== null) sizeSet.add(sm[1]);
  if (sizeSet.size === 0) {
    document.querySelectorAll('button,li,span,div').forEach((e) => {
      const t = (e.textContent || '').trim();
      if (/^(XS|S|M|L|XL|2XL|3XL|4XL|5XL)$/.test(t)) sizeSet.add(t);
    });
  }
  const colorSet = new Set();
  const colorRe = /"color"\s*:\s*"([^"]{2,30})"/gi;
  let cm; while ((cm = colorRe.exec(html)) !== null && colorSet.size < 8) colorSet.add(cm[1]);
  const url = location.href;
  const gid = (url.match(/product-p-(\d+)/) || url.match(/[?&]goods_id=(\d+)/) ||
    html.match(/goods_id["':\s]+(\d{6,})/) || [])[1] || '';
  const challenge = /risk\/challenge|captcha_type|slide to verify|verify you are human|are you a robot/i.test(html) && !meta('og:title');
  return JSON.stringify({
    title: title, image: image, priceSar: parseFloat(price) || 0,
    sizes: Array.from(sizeSet), colors: Array.from(colorSet),
    goodsId: gid, url: url, challenge: challenge
  });
})()
''';

/// Loads the SHEIN page in an in-app WebView (customer's own connection/IP,
/// which SHEIN does not block like datacenter IPs) and extracts product data.
/// The WebView stays covered by a loading overlay unless SHEIN shows a bot
/// check, in which case it is revealed so the customer can solve it once.
class SheinResolverPage extends StatefulWidget {
  final String input;
  const SheinResolverPage({super.key, required this.input});
  @override
  State<SheinResolverPage> createState() => _SheinResolverPageState();
}

class _SheinResolverPageState extends State<SheinResolverPage> {
  late final WebViewController _controller;
  Timer? _poll;
  Timer? _deadline;
  bool _challengeVisible = false;
  bool _done = false;
  int _attempts = 0;
  String? _navigatedToProduct;

  @override
  void initState() {
    super.initState();
    final url = sheinUrlFor(widget.input);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
          'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36')
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _scheduleExtract(const Duration(milliseconds: 800)),
        onWebResourceError: (_) {},
      ));
    if (url == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finish(null));
    } else {
      _controller.loadRequest(Uri.parse(url));
    }
    _deadline = Timer(const Duration(seconds: 75), () => _finish(null));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _deadline?.cancel();
    super.dispose();
  }

  void _finish(Map<String, dynamic>? result) {
    if (_done || !mounted) return;
    _done = true;
    _poll?.cancel();
    _deadline?.cancel();
    Navigator.pop(context, result);
  }

  void _scheduleExtract(Duration delay) {
    _poll?.cancel();
    _poll = Timer(delay, _extract);
  }

  Future<void> _extract() async {
    if (_done || !mounted) return;
    Map<String, dynamic> d;
    try {
      final raw = await _controller.runJavaScriptReturningResult(_extractJs);
      var s = raw.toString();
      // Android returns a JSON-encoded string, iOS the raw string.
      if (s.startsWith('"')) s = jsonDecode(s) as String;
      d = (jsonDecode(s) as Map).cast<String, dynamic>();
    } catch (_) {
      _retry();
      return;
    }
    final title = '${d['title'] ?? ''}'.trim();
    final image = '${d['image'] ?? ''}'.trim();
    final price = (d['priceSar'] as num?)?.toDouble() ?? 0;
    if (title.isNotEmpty && image.startsWith('http') && price > 0) {
      _finish(d);
      return;
    }
    if (d['challenge'] == true) {
      if (!_challengeVisible && mounted) {
        setState(() => _challengeVisible = true);
      }
      _scheduleExtract(const Duration(seconds: 2));
      return;
    }
    final gid = '${d['goodsId'] ?? ''}';
    final currentUrl = '${d['url'] ?? ''}';
    if (gid.isNotEmpty && !currentUrl.contains(gid) && _navigatedToProduct != gid) {
      _navigatedToProduct = gid;
      await _controller
          .loadRequest(Uri.parse('https://m.shein.com/sa/product-p-$gid.html'));
      return;
    }
    _retry();
  }

  void _retry() {
    _attempts++;
    if (_attempts > 14) {
      _finish(null);
      return;
    }
    _scheduleExtract(const Duration(milliseconds: 1500));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بنجيب قطعتك',
            style: TextStyle(fontFamily: 'ElMessiri', color: _plum, fontSize: 20)),
        backgroundColor: _cream,
        foregroundColor: _plum,
        elevation: 0,
      ),
      body: Column(children: [
        if (_challengeVisible)
          Container(
            width: double.infinity,
            color: const Color(0xFFF7ECE4),
            padding: const EdgeInsets.all(14),
            child: const Text(
              'شي إن طلب تأكيد بسيط، كمّليه هنا مرة واحدة وبعدها قطعتك بتظهر ليك',
              style: TextStyle(color: _plum, fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: Stack(children: [
            WebViewWidget(controller: _controller),
            if (!_challengeVisible)
              Container(
                color: _cream,
                alignment: Alignment.center,
                child: const Column(mainAxisSize: MainAxisSize.min, children: [
                  CircularProgressIndicator(color: _plum),
                  SizedBox(height: 16),
                  Text('لحظات وبنجيب ليك القطعة بسعرها ومقاساتها',
                      style: TextStyle(color: _muted, fontSize: 15)),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}
