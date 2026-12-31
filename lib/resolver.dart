import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

const _plum = Color(0xFF5C2440);
const _cream = Color(0xFFFBF6EF);
const _muted = Color(0xFF856C69);
const _gold = Color(0xFFC4964A);

/// SHEIN Saudi on www (m. loops through risk/challenge far more often in
/// embedded WebViews, and a solved check there often bounces straight back
/// with "verification failed").
String _productUrl(String goodsId) =>
    'https://www.shein.com/sa/product-p-$goodsId.html';

/// Builds the SHEIN Saudi URL to open for a pasted link or short code.
String? sheinUrlFor(String rawInput) {
  final raw = rawInput.trim();
  final link = RegExp(r'https?://[^\s]+').firstMatch(raw)?.group(0);
  if (link != null) {
    final goodsId = goodsIdOf(link);
    if (goodsId != null) return _productUrl(goodsId);
    // Share short-links (onelink.shein.com/65/...) must be loaded as-is so
    // the WebView follows SHEIN's redirect to the real product; rewriting
    // the host breaks them.
    final uri = Uri.tryParse(link);
    if (uri != null && uri.host.startsWith('onelink.')) return link;
    // Normalise any shein host (m./ar./us.) to the Saudi www store.
    if (uri != null && uri.host.contains('shein.')) {
      return Uri(
        scheme: 'https',
        host: 'www.shein.com',
        path: uri.path.startsWith('/sa/') ? uri.path : '/sa${uri.path}',
        query: uri.query.isEmpty ? null : uri.query,
      ).toString();
    }
    return link;
  }
  // Numeric Item ID (what customers actually find in the SHEIN app, e.g.
  // 74142521, possibly labelled "Item ID: 74142521") is the goods_id:
  // open the product page directly.
  final itemId = RegExp(r'(?:item[\s_-]*id|goods[\s_-]*id)[:\s#]*(\d{6,12})',
              caseSensitive: false)
          .firstMatch(raw)
          ?.group(1) ??
      RegExp(r'^\d{6,12}$').firstMatch(raw)?.group(0);
  if (itemId != null) return _productUrl(itemId);
  // Short code / SKU: search, but extraction is strict — accepted only
  // when SHEIN redirects to a URL carrying the goods_id (affiliate
  // landing), then verified on the exact product page. Search-result
  // candidates are recommendations and are never accepted, so a code
  // either returns its own product or fails, never a wrong one.
  final code = RegExp(r'\b(?:[A-Za-z0-9]{6,10}|(?:sz|sw|sh)[a-z0-9]{10,})\b',
          caseSensitive: false)
      .firstMatch(raw)
      ?.group(0);
  if (code != null) return 'https://www.shein.com/sa/pdsearch/$code/';
  return null;
}

/// The goods_id the customer actually asked for, parsed from her input
/// only (product link, goods_id/item_id param, labelled or bare numeric
/// Item ID). Null for short codes, SKUs and onelink share links, where the
/// id is learned from the redirect's final URL instead.
String? expectedGoodsIdOf(String rawInput) {
  final raw = rawInput.trim();
  final fromLink = goodsIdOf(raw);
  if (fromLink != null) return fromLink;
  return RegExp(r'(?:item[\s_-]*id|goods[\s_-]*id)[:\s#]*(\d{6,12})',
              caseSensitive: false)
          .firstMatch(raw)
          ?.group(1) ??
      RegExp(r'^\d{6,12}$').firstMatch(raw)?.group(0);
}

String? goodsIdOf(String s) =>
    RegExp(r'product-p-(\d+)').firstMatch(s)?.group(1) ??
    RegExp(r'[?&](?:goods_id|item_id)=(\d+)').firstMatch(s)?.group(1) ??
    RegExp(r'goods_id["\x27:\s]+(\d{6,})').firstMatch(s)?.group(1);

/// Generic SHEIN homepage/landing data must never be shown as a product
/// (seen live: title "SHEIN | Women's Fashion Online Shopping...", the S
/// logo as image, a promo price).
bool isProductData(String title, String image) {
  final t = title.toLowerCase();
  if (t.isEmpty) return false;
  if (t.contains("women's fashion online") ||
      t.contains('shop seasonal') ||
      t.contains('best selling dresses') ||
      t == 'shein' ||
      t.startsWith('shein |')) return false;
  final img = image.toLowerCase();
  if (img.contains('logo') || img.contains('favicon')) return false;
  return true;
}

bool _isChallengeUrl(String? url) =>
    url != null &&
    (url.contains('risk/challenge') ||
        url.contains('captcha') ||
        url.contains('/challenge'));

const _extractJs = r'''
(() => {
  const meta = (p) => {
    const el = document.querySelector('meta[property="' + p + '"],meta[name="' + p + '"]');
    return el ? (el.getAttribute('content') || '') : '';
  };
  const html = document.documentElement ? document.documentElement.innerHTML : '';
  const pick = (re) => { const m = html.match(re); return m ? m[1] : ''; };
  // og tags only, from this page's head: body JSON (goods_name/goods_img)
  // belongs to recommended products as often as to the product itself.
  let title = meta('og:title') || '';
  title = title.replace(/\s*\|\s*SHEIN.*$/i, '').trim();
  let image = meta('og:image') || '';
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
  const canonEl = document.querySelector('link[rel="canonical"]');
  const canonical = canonEl ? (canonEl.getAttribute('href') || '') : '';
  // Page identity from URL/canonical only, never the first goods_id in the
  // body HTML (that is usually a recommended product).
  const gid = (url.match(/product-p-(\d+)/) || url.match(/[?&](?:goods_id|item_id)=(\d+)/) ||
    canonical.match(/product-p-(\d+)/) || [])[1] || '';
  const cand = [];
  document.querySelectorAll('a[href]').forEach((a) => {
    const h = a.getAttribute('href') || '';
    const m = h.match(/product-p-(\d+)/) || h.match(/[?&]goods_id=(\d+)/);
    if (m && !cand.includes(m[1])) cand.push(m[1]);
  });
  const bodyText = document.body ? document.body.innerText.slice(0, 4000) : '';
  const challenge = /risk\/challenge|captcha_type/.test(url) ||
    (/slide to verify|verify you are human|are you a robot|verification failed/i.test(bodyText) && !meta('og:title'));
  return JSON.stringify({
    title: title, image: image, priceSar: parseFloat(price) || 0,
    sizes: Array.from(sizeSet), colors: Array.from(colorSet),
    goodsId: gid, url: url, canonical: canonical, challenge: challenge, candidates: cand.slice(0, 10)
  });
})()
''';

/// Loads the SHEIN page in an in-app WebView (customer's own connection/IP)
/// and extracts product data. Key rules learned from real failures:
/// - Platform-matching UA (an Android UA on iPhone trips SHEIN risk checks
///   and a correctly solved captcha still returns "verification failed").
/// - While a challenge is on screen we inject NO JavaScript and never
///   reload; we only watch the URL passively. Polling JS during the check
///   interferes with it.
/// - After the URL leaves the challenge, wait for SHEIN to set its cookies
///   and settle, then extract; if it bounces back, retry the product page
///   once (cookies from the solved check usually carry over).
/// - Failure is never a dead end: Arabic retry UI over the still-visible
///   WebView.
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
  bool _failed = false;
  bool _done = false;
  bool _extracting = false;
  int _attempts = 0;
  int _challengeRounds = 0;
  String? _targetUrl;
  String? _expectedId;
  String? _navigatedToProduct;
  bool _retriedAfterChallenge = false;

  String get _userAgent => Platform.isIOS
      ? 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_2 like Mac OS X) '
          'AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 '
          'Mobile/15E148 Safari/604.1'
      : 'Mozilla/5.0 (Linux; Android 14; SM-S918B) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';

  @override
  void initState() {
    super.initState();
    _targetUrl = sheinUrlFor(widget.input);
    _expectedId = expectedGoodsIdOf(widget.input);

    late final PlatformWebViewControllerCreationParams params;
    if (WebViewPlatform.instance is WebKitWebViewPlatform) {
      params = WebKitWebViewControllerCreationParams(
        allowsInlineMediaPlayback: true,
        mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
      );
    } else {
      params = const PlatformWebViewControllerCreationParams();
    }
    _controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(_userAgent)
      ..setBackgroundColor(_cream)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (url) {
          if (_isChallengeUrl(url)) _showChallenge();
        },
        onPageFinished: (url) {
          if (_done || _failed) return;
          if (_isChallengeUrl(url)) {
            _showChallenge();
            _watchChallenge();
          } else if (_challengeVisible) {
            // Challenge solved and SHEIN moved on: let cookies settle.
            _onChallengeSolved();
          } else {
            _scheduleExtract(const Duration(milliseconds: 1200));
          }
        },
        onWebResourceError: (_) {},
      ));

    // Android: accept third-party cookies (SHEIN risk check sets its pass
    // cookie cross-site) and DOM storage is on by default in the plugin.
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      AndroidWebViewCookieManager(
              AndroidWebViewCookieManagerCreationParams.fromPlatformWebViewCookieManagerCreationParams(
                  const PlatformWebViewCookieManagerCreationParams()))
          .setAcceptThirdPartyCookies(platform, true);
      platform.setMediaPlaybackRequiresUserGesture(false);
    }

    _controller.clearCache();
    if (_targetUrl == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showFailed());
    } else {
      _load(_targetUrl!);
    }
    _armDeadline();
  }

  void _armDeadline() {
    _deadline?.cancel();
    // Generous: solving a check by hand takes time.
    _deadline = Timer(const Duration(seconds: 180), _showFailed);
  }

  void _load(String url) {
    _controller.loadRequest(Uri.parse(url), headers: const {
      'Accept-Language': 'ar-SA,ar;q=0.9,en;q=0.8',
    });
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

  void _showFailed() {
    if (_done || !mounted) return;
    _poll?.cancel();
    _deadline?.cancel();
    setState(() {
      _failed = true;
      _challengeVisible = true; // keep WebView visible behind the retry card
    });
  }

  void _retryManually() {
    setState(() {
      _failed = false;
      _challengeVisible = false;
      _attempts = 0;
      _challengeRounds = 0;
      _retriedAfterChallenge = false;
      _navigatedToProduct = null;
      _expectedId = expectedGoodsIdOf(widget.input);
    });
    _armDeadline();
    // Reload the original target; cookies from any solved check persist in
    // the WebView store, so the second pass usually goes straight through.
    if (_targetUrl != null) _load(_targetUrl!);
  }

  void _showChallenge() {
    if (!_challengeVisible && mounted) {
      setState(() => _challengeVisible = true);
    }
  }

  /// Passive watch only: read the current URL, inject nothing, reload
  /// nothing, while the customer solves the check.
  void _watchChallenge() {
    _poll?.cancel();
    _poll = Timer(const Duration(seconds: 2), () async {
      if (_done || _failed || !mounted) return;
      final url = await _controller.currentUrl();
      if (!_isChallengeUrl(url)) {
        _onChallengeSolved();
      } else {
        _watchChallenge();
      }
    });
  }

  void _onChallengeSolved() {
    _poll?.cancel();
    _challengeRounds++;
    _attempts = 0;
    if (mounted) setState(() => _challengeVisible = false);
    _armDeadline();
    // Give SHEIN a few seconds to set pass cookies / redirect, then read.
    _scheduleExtract(const Duration(seconds: 3));
  }

  void _scheduleExtract(Duration delay) {
    if (_challengeVisible) return; // never inject JS during a check
    _poll?.cancel();
    _poll = Timer(delay, _extract);
  }

  Future<void> _extract() async {
    if (_done || _failed || _extracting || !mounted) return;
    if (_challengeVisible) return;
    _extracting = true;
    Map<String, dynamic> d;
    try {
      final raw = await _controller.runJavaScriptReturningResult(_extractJs);
      var s = raw.toString();
      if (s.startsWith('"')) s = jsonDecode(s) as String;
      d = (jsonDecode(s) as Map).cast<String, dynamic>();
    } catch (_) {
      _extracting = false;
      _retry();
      return;
    }
    _extracting = false;
    if (_done || !mounted) return;

    debugPrint('[gomriya-resolver] url=${d['url']} id=${d['goodsId']} expected=$_expectedId title=${d['title']}');
    final title = '${d['title'] ?? ''}'.trim();
    final image = '${d['image'] ?? ''}'.trim();
    final price = (d['priceSar'] as num?)?.toDouble() ?? 0;
    final pageUrl = '${d['url'] ?? ''}';
    final onProductPage = pageUrl.contains('product-p-');
    // Strict identity: the page's own id (URL/canonical) must be the id
    // from the customer's input. For onelink share links the id is learned
    // from the redirect's final URL, then locked in.
    final pageId = goodsIdOf(pageUrl) ?? goodsIdOf('${d['canonical'] ?? ''}');
    if (_expectedId == null && pageId != null) _expectedId = pageId;
    final idMatches =
        _expectedId != null && pageId == _expectedId && '${d['goodsId']}' == _expectedId;
    if (onProductPage &&
        idMatches &&
        isProductData(title, image) &&
        image.startsWith('http') &&
        price > 0) {
      _finish(d);
      return;
    }
    // Landed somewhere else (landing/recommended product): go to the
    // exact product page for the expected id, never accept other ids.
    if (_expectedId != null && _navigatedToProduct != _expectedId) {
      _navigatedToProduct = _expectedId;
      _attempts = 0;
      _load(_productUrl(_expectedId!));
      return;
    }
    // Candidates in the DOM are recommendations: never followed.

    final gid = '${d['goodsId'] ?? ''}';
    final currentUrl = '${d['url'] ?? ''}';

    if (d['challenge'] == true || _isChallengeUrl(currentUrl)) {
      // Bounced back into a check after solving once: one clean retry of
      // the product page (pass cookies usually stick), then show the
      // check again for a second solve, then the Arabic retry card.
      if (_challengeRounds >= 1 && !_retriedAfterChallenge && gid.isNotEmpty) {
        _retriedAfterChallenge = true;
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!_done && mounted) _load(_productUrl(gid));
        return;
      }
      if (_challengeRounds >= 3) {
        _showFailed();
        return;
      }
      _showChallenge();
      _watchChallenge();
      return;
    }

    if (gid.isNotEmpty &&
        !currentUrl.contains(gid) &&
        _navigatedToProduct != gid) {
      _navigatedToProduct = gid;
      _load(_productUrl(gid));
      return;
    }
    _retry();
  }

  void _retry() {
    _attempts++;
    if (_attempts > 20) {
      _showFailed();
      return;
    }
    _scheduleExtract(const Duration(milliseconds: 1800));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('بنجيب قطعتك',
            style:
                TextStyle(fontFamily: 'ElMessiri', color: _plum, fontSize: 20)),
        backgroundColor: _cream,
        foregroundColor: _plum,
        elevation: 0,
      ),
      body: Column(children: [
        if (_challengeVisible && !_failed)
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
            if (!_challengeVisible && !_failed)
              Container(
                color: _cream,
                alignment: Alignment.center,
                child: const Column(mainAxisSize: MainAxisSize.min, children: [
                  _FlyingDove(),
                  SizedBox(height: 16),
                  Text('لحظات وبنجيب ليك القطعة بسعرها ومقاساتها',
                      style: TextStyle(color: _muted, fontSize: 15)),
                ]),
              ),
            if (_failed)
              Positioned(
                left: 16,
                right: 16,
                bottom: 24,
                child: Card(
                  color: Colors.white,
                  elevation: 8,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('ما قدرنا نجيب القطعة هسي',
                          style: TextStyle(
                              color: _plum,
                              fontSize: 18,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      const Text(
                        'شي إن أخّر التحقق شوية. اضغطي حاولي مرة أخرى، وغالباً بتظهر طوالي. ولو ما ظهرت، تأكدي من الرابط أو الكود.',
                        style: TextStyle(color: _muted, height: 1.5),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                          child: FilledButton(
                            onPressed: _retryManually,
                            style: FilledButton.styleFrom(
                                backgroundColor: _plum,
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14)),
                            child: const Text('حاولي مرة أخرى'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _finish(null),
                            style: OutlinedButton.styleFrom(
                                foregroundColor: _gold,
                                side: const BorderSide(color: _gold),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14)),
                            child: const Text('إلغاء'),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

class _FlyingDove extends StatefulWidget {
  const _FlyingDove();
  @override
  State<_FlyingDove> createState() => _FlyingDoveState();
}

class _FlyingDoveState extends State<_FlyingDove>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500))
    ..repeat(reverse: true);
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = Curves.easeInOut.transform(_c.value);
      final flap = math.sin(_c.value * math.pi * 4);
      return Transform.translate(
        offset: Offset((t - 0.5) * 52, -10 * t),
        child: Transform.rotate(
          angle: -0.06 + 0.10 * t + 0.03 * flap,
          child: Transform.scale(
              scaleX: 1 + 0.05 * flap, scaleY: 1 - 0.04 * flap, child: child),
        ),
      );
    },
    child: Image.asset('assets/images/logo-transparent.png', height: 110),
  );
}
