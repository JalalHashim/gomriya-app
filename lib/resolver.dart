import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'i18n.dart';

const _plum = Color(0xFF5C2440);
const _cream = Color(0xFFFBF6EF);
const _muted = Color(0xFF856C69);
const _gold = Color(0xFFC4964A);

/// SHEIN Saudi on www (m. loops through risk/challenge far more often in
/// embedded WebViews, and a solved check there often bounces straight back
/// with "verification failed").
/// Real fetch progress (0-100) from actual stages, never a fake timer:
/// opening the link, page loaded, then extraction attempts against the
/// attempt budget, partial product data, and completion.
int fetchProgressPercent({
  required String stage,
  int attempts = 0,
  int maxAttempts = 34,
}) {
  final pct = switch (stage) {
    'opening' => 8,
    'page_started' => 25,
    'page_loaded' => 45,
    'extracting' =>
      50 + (attempts.clamp(0, maxAttempts) / maxAttempts * 35).round(),
    'product_seen' => 88,
    'challenge' => 40,
    'done' => 100,
    _ => 5,
  };
  return pct.clamp(0, 100);
}

String _productUrl(String goodsId) =>
    'https://www.shein.com/sa/product-p-$goodsId.html';

/// Builds the SHEIN Saudi URL to open for a pasted link or short code.
String? sheinUrlFor(String rawInput) {
  final raw = rawInput.trim();
  // Full SHEIN share text (title + "اكتشفي..." + onelink): URL only,
  // trailing punctuation stripped.
  final link = RegExp(r'https?://[^\s]+')
      .firstMatch(raw)
      ?.group(0)
      ?.replaceAll(RegExp(r'[.,;:!?؟،)}\]]+$'), '');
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
  final itemId =
      RegExp(
        r'(?:item[\s_-]*id|goods[\s_-]*id)[:\s#]*(\d{6,12})',
        caseSensitive: false,
      ).firstMatch(raw)?.group(1) ??
      RegExp(r'^\d{6,12}$').firstMatch(raw)?.group(0);
  if (itemId != null) return _productUrl(itemId);
  // Short code / SKU: search, but extraction is strict — accepted only
  // when SHEIN redirects to a URL carrying the goods_id (affiliate
  // landing), then verified on the exact product page. Search-result
  // candidates are recommendations and are never accepted, so a code
  // either returns its own product or fails, never a wrong one.
  // Short codes hidden for now (device test: code lands on SHEIN homepage,
  // link + Item ID work). Re-enable only when code fetch is proven; until
  // then a code is rejected with guidance, never a wrong product.
  return null;
}

/// The goods_id the customer actually asked for, parsed from her input
/// only (product link, goods_id/item_id param, labelled or bare numeric
/// Item ID). Null for short codes, SKUs and onelink share links, where the
/// id is learned from the redirect's final URL instead.
String? expectedGoodsIdOf(String rawInput) {
  final raw = rawInput.trim();
  final urlOnly = RegExp(r'https?://[^\s]+').firstMatch(raw)?.group(0);
  final fromLink = goodsIdOf(urlOnly ?? raw);
  if (fromLink != null) return fromLink;
  if (urlOnly != null) return null; // onelink: id learned from redirect
  return RegExp(
        r'(?:item[\s_-]*id|goods[\s_-]*id)[:\s#]*(\d{6,12})',
        caseSensitive: false,
      ).firstMatch(raw)?.group(1) ??
      RegExp(r'^\d{6,12}$').firstMatch(raw)?.group(0);
}

String? goodsIdOf(String s) =>
    RegExp(r'product-p-(\d+)').firstMatch(s)?.group(1) ??
    // Share/onelink final URLs: ...Jeans-p-74142521-cat-1934.html
    RegExp(r'-p-(\d{6,})(?:-cat-|\.html)').firstMatch(s)?.group(1) ??
    RegExp(r'[?&](?:goods_id|item_id)=(\d+)').firstMatch(s)?.group(1) ??
    RegExp(r'goods_id["\x27:\s]+(\d{6,})').firstMatch(s)?.group(1);

/// Alternate search URLs for a short code, tried in order when one lands
/// on the generic homepage (seen live for PQWRT53 on www pdsearch).
List<String> codeSearchUrls(String code) => [
  'https://www.shein.com/sa/pdsearch/$code/',
  'https://m.shein.com/sa/pdsearch/$code/',
  'https://www.shein.com/sa/search?keywords=$code',
  'https://m.shein.com/ar-en/pdsearch/$code/',
];

String? shortCodeOf(String rawInput) {
  if (expectedGoodsIdOf(rawInput) != null) return null;
  if (rawInput.contains('http')) return null;
  return RegExp(
    r'\b(?:[A-Za-z0-9]{6,10}|(?:sz|sw|sh)[a-z0-9]{10,})\b',
    caseSensitive: false,
  ).firstMatch(rawInput.trim())?.group(0);
}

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
      t.startsWith('shein |'))
    return false;
  final img = image.toLowerCase();
  if (img.contains('logo') || img.contains('favicon')) return false;
  return true;
}

/// Whether extracted data is the exact product the customer asked for.
/// The URL's own goods_id is authoritative; a differing canonical (SHEIN
/// often canonicalises to another storefront) must not reject the exact
/// product page she is looking at. Image may come from the gallery list.
bool isAcceptableProductData(Map<String, dynamic> d, String? expectedId) {
  final title = '${d['title'] ?? ''}'.trim();
  var image = '${d['image'] ?? ''}'.trim();
  if (!image.startsWith('http')) {
    final imgs = (d['images'] as List?) ?? const [];
    for (final e in imgs) {
      if ('$e'.startsWith('http')) {
        image = '$e';
        break;
      }
    }
  }
  final price = (d['priceSar'] as num?)?.toDouble() ?? 0;
  final pageId =
      goodsIdOf('${d['url'] ?? ''}') ??
      (('${d['goodsId'] ?? ''}').isNotEmpty ? '${d['goodsId']}' : null);
  if (pageId == null) return false;
  if (expectedId != null && pageId != expectedId) return false;
  return isProductData(title, image) && image.startsWith('http') && price > 0;
}

bool _isChallengeUrl(String? url) =>
    url != null &&
    (url.contains('risk/challenge') ||
        url.contains('captcha') ||
        url.contains('/challenge'));

/// Strict challenge verdict. A product page contains image *sliders* and
/// "verify" badges, so generic class matches must never count: only a
/// challenge URL, a visible captcha element, or explicit verify text
/// while NO product data is present. (False positives here looped
/// watch->solved->extract, re-arming the deadline every round: the
/// "very long then fails" fetch.)
bool isStrictChallenge({
  required String url,
  required bool visibleCaptcha,
  required bool verifyText,
  required bool hasProductData,
}) {
  if (_isChallengeUrl(url)) return true;
  if (hasProductData) return false;
  return visibleCaptcha || verifyText;
}

/// Fetch budget: fail fast with a retry card instead of spinning for
/// minutes. Challenge solving gets its own longer allowance, counted
/// only while a real challenge is on screen.
const fetchBudget = Duration(seconds: 28);
const challengeBudget = Duration(seconds: 150);
const maxExtractAttempts = 34;
const extractInterval = Duration(milliseconds: 650);
const extractJsTimeout = Duration(seconds: 2);

/// Successful fetch cache: repeat taps on the same goods_id open
/// instantly; older entries are only a fallback after a failed live
/// fetch and are flagged stale so price is re-confirmed before order.
const cacheFreshFor = Duration(minutes: 30);
const cacheFallbackFor = Duration(hours: 24);
bool cacheIsFresh(int cachedAtMs, int nowMs) =>
    nowMs - cachedAtMs >= 0 &&
    nowMs - cachedAtMs <= cacheFreshFor.inMilliseconds;
bool cacheIsUsableFallback(int cachedAtMs, int nowMs) =>
    nowMs - cachedAtMs >= 0 &&
    nowMs - cachedAtMs <= cacheFallbackFor.inMilliseconds;

const _extractJs = r'''
(() => {
  // Auto-dismiss cookie / app-install banners that cover the product.
  try {
    Array.from(document.querySelectorAll('button')).slice(0, 40).forEach((e) => {
      const t = (e.textContent || '').trim();
      if (/^(accept|accept all|قبول|موافق|agree)$/i.test(t) && e.offsetParent) e.click();
    });
    document.querySelectorAll('[class*="app-banner"] [class*="close"],[class*="smart-banner"] [class*="close"],[id*="cookie"] [class*="close"]').forEach((e) => e.click());
  } catch (_) {}
  const meta = (p) => {
    const el = document.querySelector('meta[property="' + p + '"],meta[name="' + p + '"]');
    return el ? (el.getAttribute('content') || '') : '';
  };
  // Never serialize the whole document (multi-MB on SHEIN, blocks the
  // WKWebView main thread every poll). Head meta + script JSON only.
  const html = (document.head ? document.head.innerHTML : '') +
    Array.from(document.querySelectorAll('script:not([src])')).slice(0, 30)
      .map((sc) => (sc.textContent || '').slice(0, 200000)).join('\n');
  const pick = (re) => { const m = html.match(re); return m ? m[1] : ''; };
  // JSON-LD product block, when present, is the page's own product.
  let ld = {};
  try {
    document.querySelectorAll('script[type="application/ld+json"]').forEach((sc) => {
      const j = JSON.parse(sc.textContent || '{}');
      const items = Array.isArray(j) ? j : (j['@graph'] || [j]);
      items.forEach((it) => { if (it && /product/i.test(it['@type'] || '')) ld = it; });
    });
  } catch (_) {}
  let title = meta('og:title') || ld.name || '';
  if (!title) {
    const h1 = document.querySelector('h1');
    title = h1 ? (h1.textContent || '').trim() : '';
  }
  if (!title) title = (document.title || '').trim();
  title = title.replace(/\s*\|\s*SHEIN.*$/i, '').trim();
  let image = meta('og:image') || '';
  if (!image && ld.image) image = Array.isArray(ld.image) ? (ld.image[0] || '') : ld.image;
  if (!image) {
    // Main gallery image: largest visible product-ish img in upper page.
    let best = '', bestArea = 0;
    document.querySelectorAll('img').forEach((im) => {
      const src = im.currentSrc || im.src || im.getAttribute('data-src') || '';
      if (!/^https?:/.test(src) || /logo|favicon|icon|sprite/i.test(src)) return;
      const r = im.getBoundingClientRect();
      const area = r.width * r.height;
      if (r.top < 1200 && area > bestArea) { bestArea = area; best = src; }
    });
    image = best;
  }
  if (image.startsWith('//')) image = 'https:' + image;
  // Current SALE price first (after discount), retail/original second.
  // meta product:price:amount is often the pre-discount price — last resort.
  const amt = (v) => {
    if (v == null) return 0;
    if (typeof v === 'object') v = v.amount ?? v.value ?? v.price;
    const n = parseFloat(String(v).replace(/,/g, ''));
    return isFinite(n) && n > 0 ? n : 0;
  };
  let sale = 0, retail = 0, priceSource = '';
  const gidEarly = ((location.href.match(/product-p-(\d+)/) ||
    location.href.match(/-p-(\d{6,})(?:-cat-|\.html)/) || [])[1] || '');
  let priceNodes = 0;
  const scanPrices = (node, depth) => {
    if (!node || depth > 9 || ++priceNodes > 4000) return;
    if (typeof node === 'string') {
      if (node.length > 200 && /salePrice|retailPrice/.test(node)) {
        try { scanPrices(JSON.parse(node), depth + 1); } catch (_) {}
      }
      return;
    }
    if (Array.isArray(node)) { node.forEach((n) => scanPrices(n, depth + 1)); return; }
    if (typeof node === 'object') {
      const nid = String(node.goods_id || node.goodsId || '');
      if (nid && gidEarly && nid !== gidEarly) return;
      if (!sale) sale = amt(node.salePrice) || amt(node.sale_price) ||
        amt(node.flashSalePrice) || amt(node.promotionPrice) ||
        amt(node.discountPrice) || amt(node.discount_price) ||
        amt(node.finalPrice) || amt(node.currentPrice);
      if (!retail) retail = amt(node.retailPrice) || amt(node.retail_price) ||
        amt(node.originalPrice) || amt(node.marketPrice);
      Object.values(node).forEach((v) => {
        if (v && typeof v === 'object') scanPrices(v, depth + 1);
      });
    }
  };
  try { scanPrices(window.gbProductDetail, 0); } catch (_) {}
  try { scanPrices(window.productIntroData, 0); } catch (_) {}
  if (sale) priceSource = 'structured-salePrice';
  // HTML fallback restricted to the segment around THIS goods_id, so a
  // recommended product's price can never be picked.
  const segAround = () => {
    if (!gidEarly) return html;
    const idx = html.indexOf(gidEarly);
    if (idx < 0) return html;
    return html.slice(Math.max(0, idx - 30000), idx + 60000);
  };
  const seg = segAround();
  const pickSeg = (re) => { const m = seg.match(re); return m ? m[1] : ''; };
  if (!sale) sale = amt(pickSeg(/"salePrice"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/)) ||
    amt(pickSeg(/"sale_price"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/)) ||
    amt(pickSeg(/"(?:salePrice|sale_price|flashSalePrice|promotionPrice)"\s*:\s*"?([\d.]+)/));
  if (!retail) retail = amt(pickSeg(/"retailPrice"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/)) ||
    amt(pickSeg(/"retail_price"\s*:\s*\{[^}]*"amount"\s*:\s*"?([\d.]+)/)) ||
    amt(pickSeg(/"(?:retailPrice|retail_price|originalPrice)"\s*:\s*"?([\d.]+)/));
  if (sale && !priceSource) priceSource = 'html-salePrice';
  // Visible DOM prices: SHEIN often renders ONE container whose text is
  // "81.00 72.00" (retail first) — taking its first number gives the
  // HIGH price. So collect every candidate, mark struck-through ones
  // (self or parent), and compare: the current sale is the prominent
  // non-struck price, the original is the struck price above it.
  const domPrices = [];
  document.querySelectorAll('[class*="price"],[class*="Price"],[data-price]').forEach((e) => {
    const r = e.getBoundingClientRect();
    if (r.top > 1600 || r.width === 0) return;
    const cls = String(e.className || '');
    if (/club|coupon|save|off|discount-label|installment|shipping/i.test(cls)) return;
    let struck = /old|origin|retail|before|del|strike/i.test(cls);
    let node = e;
    for (let i = 0; i < 3 && node; i++) {
      const deco = getComputedStyle(node).textDecorationLine || '';
      if (deco.includes('line-through')) struck = true;
      node = node.parentElement;
    }
    const font = parseFloat(getComputedStyle(e).fontSize) || 0;
    const nums = (e.textContent || '').replace(/,/g, '')
      .match(/\d+(?:\.\d{1,2})?/g) || [];
    nums.forEach((n) => {
      const v = parseFloat(n);
      if (v > 0) domPrices.push({v: v, struck: struck, font: font, top: r.top, cls: cls.slice(0, 60)});
    });
  });
  const nonStruck = domPrices.filter((d) => !d.struck)
    .sort((a, b) => (b.font - a.font) || (a.top - b.top));
  const struckVals = domPrices.filter((d) => d.struck).map((d) => d.v);
  const domRetail = struckVals.length ? Math.max.apply(null, struckVals) : 0;
  // Prominent non-struck price that sits below a struck original is the
  // real current sale price, even if structured salePrice == retail.
  let domSale = 0;
  for (const d of nonStruck) {
    if (domRetail && d.v < domRetail) { domSale = d.v; break; }
  }
  if (!domSale && nonStruck.length && (!sale || nonStruck[0].v < sale)) {
    domSale = nonStruck[0].v;
  }
  let price = sale;
  if (domSale && (!price || domSale < price) &&
      (domRetail > domSale || !retail || domSale < retail)) {
    price = domSale;
    priceSource = 'dom-sale';
  }
  if (!price) {
    price = amt(ld.offers &&
      (ld.offers.price || (Array.isArray(ld.offers) && ld.offers[0] && ld.offers[0].price)));
    if (price) priceSource = 'jsonld';
  }
  if (!price) price = amt(meta('product:price:amount'));
  if (domRetail > price) retail = Math.max(retail, domRetail);
  if (retail && price && retail <= price) retail = 0;
  const priceDebug = {sale: sale, retail: retail, domSale: domSale,
    domRetail: domRetail, source: priceSource,
    dom: domPrices.slice(0, 8)};
  const sizeSet = new Set();
  const sizeRe = /"attr_value_name"\s*:\s*"(XS|S|M|L|XL|2XL|3XL|4XL|5XL)"/g;
  let sm; while ((sm = sizeRe.exec(html)) !== null) sizeSet.add(sm[1]);
  if (sizeSet.size === 0) {
    document.querySelectorAll('button,li,span,div').forEach((e) => {
      const t = (e.textContent || '').trim();
      if (/^(XS|S|M|L|XL|2XL|3XL|4XL|5XL)$/.test(t)) sizeSet.add(t);
    });
  }
  // Real colour options with swatch images: structured sale-attr data
  // first (attr_value_name + attr_value_image), DOM swatches second.
  const colorMap = new Map();
  // A colour name must contain a real colour word (EN or AR). This rejects
  // seller/store names (e.g. 'CHEN LIANGLING') leaking from page data.
  const colorWords = /black|white|grey|gray|silver|gold|beige|brown|tan|khaki|cream|ivory|apricot|pink|rose|red|burgundy|maroon|wine|purple|violet|lilac|lavender|blue|navy|teal|turquoise|green|olive|mint|yellow|mustard|orange|coral|peach|nude|champagne|bronze|copper|multicolor|multi|colorblock|floral|print|stripe|plaid|check|denim|wash|أسود|أبيض|رمادي|فضي|ذهبي|بيج|بني|كريمي|وردي|أحمر|عنابي|خمري|بنفسجي|ليلكي|أزرق|كحلي|أخضر|زيتوني|أصفر|برتقالي|خوخي|مشجر|مخطط/i;
  const isColorName = (n) => !!n && n.length <= 40 &&
    !/seller|store|shop|brand|shein|club|trend/i.test(n) &&
    colorWords.test(n);
  const addColor = (name, img) => {
    name = (name || '').trim();
    if (!isColorName(name)) return;
    let u = (img || '').replace(/\\\//g, '/').trim();
    if (u.startsWith('//')) u = 'https:' + u;
    // Swatch must be a real image URL, never placeholder/logo/banner.
    if (!/^https?:/.test(u) ||
        /logo|favicon|icon|sprite|avatar|placeholder|blank|banner|promo/i.test(u) ||
        !/\.(jpe?g|png|webp)(\?|$)/i.test(u)) u = '';
    const prev = colorMap.get(name.toLowerCase());
    if (!prev || (!prev.image && u)) {
      colorMap.set(name.toLowerCase(), {name: name, image: u});
    }
  };
  let colorNodes = 0;
  const walkColors = (node, depth) => {
    if (!node || depth > 9 || colorMap.size >= 16 || ++colorNodes > 4000) return;
    if (Array.isArray(node)) { node.forEach((n) => walkColors(n, depth + 1)); return; }
    if (typeof node === 'object') {
      const attrName = String(node.attr_name || node.attrName || node.name || '');
      const vals = node.attr_value_list || node.attrValueList || node.values;
      if (/size|المقاس/i.test(attrName) && Array.isArray(vals)) {
        vals.forEach((v) => {
          const n = v && typeof v === 'object'
            ? String(v.attr_value_name || v.attrValueName || v.name || '') : String(v || '');
          if (/^(XS|S|M|L|XL|2XL|3XL|4XL|5XL)$/.test(n.trim())) sizeSet.add(n.trim());
        });
      }
      if (/color|colour|اللون/i.test(attrName) && Array.isArray(vals)) {
        vals.forEach((v) => {
          if (v && typeof v === 'object') {
            addColor(v.attr_value_name || v.attrValueName || v.name || v.value,
              v.attr_value_image || v.attrValueImage || v.image_url ||
              v.color_image || v.img_url || v.image || '');
          }
        });
      }
      Object.values(node).forEach((v) => {
        if (v && typeof v === 'object') walkColors(v, depth + 1);
      });
    }
  };
  try { walkColors(window.gbProductDetail, 0); } catch (_) {}
  try { walkColors(window.productIntroData, 0); } catch (_) {}
  if (colorMap.size === 0) {
    document.querySelectorAll(
      '[class*="color"] img,[class*="Color"] img,[class*="swatch"] img'
    ).forEach((im) => {
      const r = im.getBoundingClientRect();
      if (r.top > 2400 || r.width > 160) return;
      const name = im.getAttribute('alt') || im.getAttribute('title') ||
        (im.closest('[title]') || {}).title || '';
      addColor(name, im.currentSrc || im.src || im.getAttribute('data-src') || '');
    });
  }
  const colorOptions = Array.from(colorMap.values());
  const url = location.href;
  const canonEl = document.querySelector('link[rel="canonical"]');
  const canonical = canonEl ? (canonEl.getAttribute('href') || '') : '';
  const gidOf = (u) => ((u || '').match(/product-p-(\d+)/) ||
    (u || '').match(/-p-(\d{6,})(?:-cat-|\.html)/) ||
    (u || '').match(/[?&](?:goods_id|item_id)=(\d+)/) || [])[1] || '';
  const gid = gidOf(url) || gidOf(canonical);
  // Search-result candidates with context, so Dart can pick the exact
  // code match (href/text carries the code) or the first true result.
  const cand = [];
  if (!gid) document.querySelectorAll('a[href]').forEach((a) => {
    const h = a.getAttribute('href') || '';
    const id = gidOf(h);
    if (id && !cand.some((c) => c.id === id)) {
      cand.push({id: id, href: h, text: (a.textContent || '').trim().slice(0, 120)});
    }
  });
  // All gallery images: real distinct photos only. Size variants of the
  // same photo (srcset entries, _thumbnail_405x552, ?imwidth=) share one
  // identity key and collapse to the largest variant.
  const imgKey = (u) => {
    let k = (u || '').split('?')[0].toLowerCase();
    k = k.replace(/^https?:\/\/[^/]+/, '');
    k = k.replace(/_(thumbnail|square|crop|small|medium|large)[^/]*?(?=\.[a-z]+$)/, '');
    k = k.replace(/_\d+x\d+(?=\.[a-z]+$)/, '');
    k = k.replace(/-\d+x\d+(?=\.[a-z]+$)/, '');
    return k;
  };
  const imgScore = (u) => {
    const m = (u || '').match(/(\d{3,4})x(\d{3,4})/);
    return (m ? parseInt(m[1]) : 900) - (/_(thumbnail|square|crop)/.test(u) ? 50 : 0);
  };
  const imgMap = new Map();
  const addImg = (u) => {
    if (!u || typeof u !== 'string') return;
    u = u.replace(/\\\//g, '/').trim();
    if (u.startsWith('//')) u = 'https:' + u;
    if (!/^https?:/.test(u) || /logo|favicon|icon|sprite|avatar|banner|promo|trend|club|campaign|coupon|store|seller|shop[-_]|header|footer/i.test(u)) return;
    if (!/\.(jpe?g|png|webp)(\?|$)/i.test(u)) return;
    const clean = u.split('?')[0];
    const k = imgKey(clean);
    if (!imgMap.has(k) || imgScore(clean) > imgScore(imgMap.get(k))) {
      imgMap.set(k, clean);
    }
  };
  addImg(image);
  // 1) Structured page data for THIS product: walk gbProductDetail /
  // productIntroData, collecting gallery arrays (detail_image etc.).
  const galleryKeys = /^(detail_image|detail_images|goods_imgs|product_imgs|origin_image|original_img|goods_img)$/i;
  let imgNodes = 0;
  const walk = (node, depth) => {
    if (!node || depth > 8 || imgMap.size >= 12 || ++imgNodes > 4000) return;
    if (Array.isArray(node)) { node.forEach((n) => walk(n, depth + 1)); return; }
    if (typeof node === 'object') {
      const nid = String(node.goods_id || node.goodsId || '');
      if (nid && gid && nid !== gid) return; // recommended/other product
      Object.keys(node).forEach((k) => {
        if (/promo|banner|trend|club|campaign|coupon|recommend|store|seller|shop|advert/i.test(k)) return;
        const v = node[k];
        if (galleryKeys.test(k)) {
          if (typeof v === 'string') addImg(v);
          else if (Array.isArray(v)) v.forEach((e) => {
            if (typeof e === 'string') addImg(e); else walk(e, depth + 1);
          });
          else walk(v, depth + 1);
        } else if (v && typeof v === 'object') walk(v, depth + 1);
      });
    }
  };
  try { walk(window.gbProductDetail, 0); } catch (_) {}
  try { walk(window.productIntroData, 0); } catch (_) {}
  // 2) detail_image arrays embedded in script text.
  const segRe = /"detail_images?"\s*:\s*\[([\s\S]{0,8000}?)\]/g;
  let segMatch;
  while ((segMatch = segRe.exec(html)) !== null && imgMap.size < 12) {
    const urlRe = /https?:\\?\/\\?\/[^"'\s]+?\.(?:jpe?g|png|webp)/gi;
    let um;
    while ((um = urlRe.exec(segMatch[1])) !== null) addImg(um[0]);
  }
  // 3) DOM gallery only (carousel/swiper/thumbnails near top), largest
  // srcset entry per img — never every variant.
  const gallerySels = '[class*="swiper"] img,[class*="carousel"] img,[class*="product-intro"] img,[class*="main-image"] img,[class*="thumbnail"] img,[class*="gallery"] img';
  document.querySelectorAll(gallerySels).forEach((im) => {
    const r = im.getBoundingClientRect();
    if (r.top > 1600 || r.width < 40) return;
    if (im.closest('[class*="banner"],[class*="promo"],[class*="trend"],[class*="club"],[class*="campaign"],[class*="recommend"],header,footer')) return;
    let best = im.currentSrc || im.src || im.getAttribute('data-src') || '';
    const ss = im.getAttribute('srcset') || '';
    ss.split(',').forEach((part) => {
      const u = part.trim().split(' ')[0];
      if (u && imgScore(u) > imgScore(best)) best = u;
    });
    addImg(best);
  });
  const imgSet = Array.from(imgMap.values()).slice(0, 12);
  const hasProductData = !!(title && price > 0 && image);
  let visibleCaptcha = false, verifyText = false;
  if (!hasProductData) {
    document.querySelectorAll('[class*="captcha"],[id*="captcha"],iframe[src*="captcha"],iframe[src*="challenge"]').forEach((e) => {
      const r = e.getBoundingClientRect();
      if (r.width > 40 && r.height > 20) visibleCaptcha = true;
    });
    const bodyText = document.body ? (document.body.textContent || '').slice(0, 6000) : '';
    verifyText = /slide to verify|verify you are human|are you a robot|security verification|drag the slider|اسحب للتحقق/i.test(bodyText);
  }
  const challenge = /risk\/challenge|captcha_type|\/challenge/.test(url) ||
    (!hasProductData && (visibleCaptcha || verifyText));
  const soldOut = !price && /sold out|out of stock|نفدت|غير متوفر/i.test(
    document.body ? (document.body.textContent || '').slice(0, 6000) : '');
  // Same-origin API hints from resource timing, to learn SHEIN's product
  // endpoint from a real device session (names only, no payloads).
  let apiHints = [];
  try {
    apiHints = performance.getEntriesByType('resource')
      .map((e) => e.name).filter((u) => /api|bff/i.test(u) && /goods|product|detail/i.test(u))
      .slice(0, 5).map((u) => u.split('?')[0].slice(0, 160));
  } catch (_) {}
  return JSON.stringify({
    title: title, image: image, priceSar: price || 0, oldPriceSar: retail || 0,
    sizes: Array.from(sizeSet), colors: colorOptions.map((c) => c.name), colorOptions: colorOptions,
    goodsId: gid, url: url, canonical: canonical, challenge: challenge, images: imgSet.slice(0, 12),
    candidates: cand.slice(0, 20), priceDebug: priceDebug,
    visibleCaptcha: visibleCaptcha, verifyText: verifyText,
    hasProductData: hasProductData, soldOut: soldOut, apiHints: apiHints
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
  bool _reloadedIncomplete = false;
  String? _code;
  int _codeUrlIndex = 0;
  String _lastReason = 'start';
  int _reloads = 0;
  int _progress = 8;
  String _progressStage = 'فتح صفحة القطعة';

  void _setProgress(String stage, String label) {
    final pct = fetchProgressPercent(stage: stage, attempts: _attempts);
    if (!mounted) return;
    // Progress only moves forward within one fetch.
    if (pct >= _progress || stage == 'opening') {
      setState(() {
        _progress = pct;
        _progressStage = label;
      });
    }
  }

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
    _code = shortCodeOf(widget.input);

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
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _setProgress('page_started', 'فتح صفحة القطعة');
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
              _setProgress('page_loaded', 'قراءة السعر بعد الخصم');
              _scheduleExtract(const Duration(milliseconds: 350));
            }
          },
          onUrlChange: (change) {
            final url = change.url;
            if (_done || _failed) return;
            if (_isChallengeUrl(url)) {
              _showChallenge();
            } else if (_challengeVisible) {
              _onChallengeSolved();
            } else {
              _scheduleExtract(const Duration(milliseconds: 350));
            }
          },
          onWebResourceError: (_) {},
        ),
      );

    // Android: accept third-party cookies (SHEIN risk check sets its pass
    // cookie cross-site) and DOM storage is on by default in the plugin.
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      AndroidWebViewCookieManager(
        AndroidWebViewCookieManagerCreationParams.fromPlatformWebViewCookieManagerCreationParams(
          const PlatformWebViewCookieManagerCreationParams(),
        ),
      ).setAcceptThirdPartyCookies(platform, true);
      platform.setMediaPlaybackRequiresUserGesture(false);
    }

    // Never clear cache/cookies: SHEIN's pass cookie from a solved check
    // must survive, or every fetch bounces back into verification.
    if (_expectedId != null) {
      _tryFreshCache(_expectedId!);
    }
    if (_targetUrl == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showFailed());
    } else {
      _load(_targetUrl!);
      _scheduleExtract(const Duration(milliseconds: 700));
    }
    _armDeadline();
  }

  DateTime _startedAt = DateTime.now();
  void _armDeadline() {
    _deadline?.cancel();
    // Fail fast: 40s of fetching, or 150s total while a real challenge
    // is being solved by hand. Never re-armed in a loop.
    final budget = _challengeVisible ? challengeBudget : fetchBudget;
    final left = budget - DateTime.now().difference(_startedAt);
    _deadline = Timer(
      left.isNegative ? Duration.zero : left,
      _showFailed,
    );
  }

  Map<String, dynamic>? _cachedFallback;
  Future<void> _tryFreshCache(String goodsId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('gomriya_fetch_$goodsId');
      if (raw == null) return;
      final entry = (jsonDecode(raw) as Map).cast<String, dynamic>();
      final at = (entry['cachedAt'] as num?)?.toInt() ?? 0;
      final data = (entry['data'] as Map?)?.cast<String, dynamic>();
      if (data == null) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (cacheIsUsableFallback(at, now)) {
        _cachedFallback = {...data, 'staleCache': true, 'cachedAt': at};
      }
      if (cacheIsFresh(at, now) && isAcceptableProductData(data, goodsId)) {
        _finish(data);
      }
    } catch (_) {}
  }

  Future<void> _saveCache(Map<String, dynamic> d) async {
    final id = '${d['goodsId'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'gomriya_fetch_$id',
        jsonEncode({
          'cachedAt': DateTime.now().millisecondsSinceEpoch,
          'data': d,
        }),
      );
    } catch (_) {}
  }

  void _load(String url) {
    _controller.loadRequest(
      Uri.parse(url),
      headers: {'Accept-Language': isEnglish ? 'en-SA,en;q=0.9,ar;q=0.7' : 'ar-SA,ar;q=0.9,en;q=0.8'},
    );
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
    if (_cachedFallback != null && _lastReason != 'sold_out') {
      _finish(_cachedFallback);
      return;
    }
    _poll?.cancel();
    _deadline?.cancel();
    setState(() {
      _failed = true;
      _challengeVisible = false; // SHEIN page must not stay visible/stuck
    });
  }

  void _retryManually() {
    _progress = 8;
    setState(() {
      _failed = false;
      _challengeVisible = false;
      _attempts = 0;
      _challengeRounds = 0;
      _retriedAfterChallenge = false;
      _reloadedIncomplete = false;
      _reloads = 0;
      _lastReason = 'manual_retry';
      _navigatedToProduct = null;
      _codeUrlIndex = 0;
      _expectedId = expectedGoodsIdOf(widget.input);
    });
    _startedAt = DateTime.now();
    _armDeadline();
    // Reload the original target; cookies from any solved check persist in
    // the WebView store, so the second pass usually goes straight through.
    if (_targetUrl != null) _load(_targetUrl!);
  }

  void _showChallenge() {
    if (!_challengeVisible && mounted) {
      setState(() => _challengeVisible = true);
      _armDeadline();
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
    _setProgress('extracting', 'قراءة السعر والمقاسات والألوان');
    Map<String, dynamic> d;
    try {
      final raw = await _controller
          .runJavaScriptReturningResult(_extractJs)
          .timeout(extractJsTimeout);
      var s = raw.toString();
      if (s.startsWith('"')) s = jsonDecode(s) as String;
      d = (jsonDecode(s) as Map).cast<String, dynamic>();
    } catch (e) {
      _lastReason = 'js_error:$e';
      _extracting = false;
      _retry();
      return;
    }
    _extracting = false;
    if (_done || !mounted) return;

    debugPrint(
      '[gomriya-resolver] url=${d['url']} id=${d['goodsId']} expected=$_expectedId title=${d['title']} price=${d['priceSar']} old=${d['oldPriceSar']} debug=${d['priceDebug']}',
    );
    // Challenge first: never navigate/reload over a verification screen,
    // and always reveal it so the customer can solve it.
    final strictChallenge = isStrictChallenge(
      url: '${d['url'] ?? ''}',
      visibleCaptcha: d['visibleCaptcha'] == true,
      verifyText: d['verifyText'] == true,
      hasProductData: d['hasProductData'] == true,
    );
    if ((d['apiHints'] as List?)?.isNotEmpty == true) {
      debugPrint('[gomriya-resolver] apiHints=${d['apiHints']}');
    }
    if (strictChallenge) {
      _lastReason = 'challenge';
      if (_challengeRounds >= 3) {
        _showFailed();
        return;
      }
      _showChallenge();
      _watchChallenge();
      return;
    }
    if (d['soldOut'] == true && _attempts >= 3) {
      _lastReason = 'sold_out';
      _showFailed();
      return;
    }
    final image = '${d['image'] ?? ''}'.trim();
    final pageUrl = '${d['url'] ?? ''}';
    final onProductPage =
        pageUrl.contains('product-p-') || goodsIdOf(pageUrl) != null;
    // Strict identity: the page's own id (URL/canonical) must be the id
    // from the customer's input. For onelink share links the id is learned
    // from the redirect's final URL, then locked in.
    final pageId = goodsIdOf(pageUrl) ?? goodsIdOf('${d['canonical'] ?? ''}');
    if (_expectedId == null && pageId != null) _expectedId = pageId;
    final idMatches = _expectedId != null && pageId == _expectedId;
    if ('${d['title'] ?? ''}'.isNotEmpty && (d['priceSar'] as num? ?? 0) > 0) {
      _setProgress('product_seen', 'تجهيز قطعتك');
    }
    if (isAcceptableProductData(d, _expectedId)) {
      // Normalise so the product page always has image + id.
      if (!image.startsWith('http')) {
        final imgs = (d['images'] as List?) ?? const [];
        for (final e in imgs) {
          if ('$e'.startsWith('http')) {
            d['image'] = '$e';
            break;
          }
        }
      }
      d['goodsId'] = pageId ?? _expectedId;
      _saveCache(d);
      _finish(d);
      return;
    }
    // On the exact product page but data still settling (price/image not
    // rendered yet): keep extracting in place, reload once if stuck.
    if (onProductPage && idMatches && _attempts >= 10 && _reloads < 1) {
      _reloads++;
      _reloadedIncomplete = _reloads >= 1;
      _load(_productUrl(_expectedId!));
      _scheduleExtract(const Duration(seconds: 2));
      return;
    }
    // Short code: search page may list the exact result, or bounce to
    // the generic homepage — then try the next search URL variant.
    if (_code != null && _expectedId == null) {
      final cands = (d['candidates'] as List?) ?? const [];
      Map? exact;
      for (final c in cands) {
        if (c is Map &&
            ('${c['href']}'.toLowerCase().contains(_code!.toLowerCase()) ||
                '${c['text']}'.toLowerCase().contains(_code!.toLowerCase()))) {
          exact = c;
          break;
        }
      }
      final onSearch =
          pageUrl.contains('pdsearch') ||
          pageUrl.contains('search') ||
          pageUrl.toLowerCase().contains(_code!.toLowerCase());
      final pick =
          exact ??
          (onSearch && cands.isNotEmpty && cands.first is Map
              ? cands.first as Map
              : null);
      if (pick != null) {
        _expectedId = '${pick['id']}';
        _navigatedToProduct = _expectedId;

        _load(_productUrl(_expectedId!));
        return;
      }
      // Homepage / no results: next alternate search URL.
      if (_attempts >= 4) {
        final urls = codeSearchUrls(_code!);
        if (_codeUrlIndex + 1 < urls.length) {
          _codeUrlIndex++;

          _load(urls[_codeUrlIndex]);
          return;
        }
      }
    }
    // Landed somewhere else (landing/recommended product): go to the
    // exact product page for the expected id, never accept other ids.
    if (_expectedId != null && _navigatedToProduct != _expectedId) {
      _navigatedToProduct = _expectedId;

      _load(_productUrl(_expectedId!));
      return;
    }
    // Candidates in the DOM are recommendations: never followed.

    final gid = '${d['goodsId'] ?? ''}';
    final currentUrl = '${d['url'] ?? ''}';

    if (strictChallenge) {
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
    _lastReason = 'incomplete:title=${'${d['title'] ?? ''}'.isNotEmpty} price=${d['priceSar']} image=${image.startsWith('http')} pageId=$pageId expected=$_expectedId url=$pageUrl';
    _retry();
  }

  void _retry() {
    // Weak network: if we already have this exact item cached, show it
    // after a short live attempt instead of making her wait the budget.
    if (_cachedFallback != null &&
        DateTime.now().difference(_startedAt) > const Duration(seconds: 12)) {
      _finish(_cachedFallback);
      return;
    }
    _attempts++;
    debugPrint('[gomriya-resolver] retry attempt=$_attempts reason=$_lastReason expected=$_expectedId');
    if (_attempts > maxExtractAttempts) {
      _showFailed();
      return;
    }
    _scheduleExtract(extractInterval);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TrText(
          'بنجيب قطعتك',
          style: TextStyle(fontFamily: isEnglish ? null : 'ElMessiri', color: _plum, fontSize: 20),
        ),
        backgroundColor: _cream,
        foregroundColor: _plum,
        elevation: 0,
      ),
      body: Column(
        children: [
          if (_challengeVisible && !_failed)
            Container(
              width: double.infinity,
              color: const Color(0xFFF7ECE4),
              padding: const EdgeInsets.all(14),
              child: const TrText(
                'شي إن طلب تأكيد بسيط، كمّليه هنا مرة واحدة وبعدها قطعتك بتظهر ليك',
                style: TextStyle(color: _plum, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (!_challengeVisible)
                  Container(
                    color: _cream,
                    alignment: Alignment.center,
                    child: _failed
                        ? const SizedBox.shrink()
                        : _FetchingOverlay(progress: _progress, stageLabel: _progressStage),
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
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const TrText(
                              'ما قدرنا نجيب القطعة هسي',
                              style: TextStyle(
                                color: _plum,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const TrText(
                              'شي إن أخّر التحقق شوية. اضغطي حاولي مرة أخرى، وغالباً بتظهر طوالي. ولو ما ظهرت، تأكدي من الرابط أو Item ID.',
                              style: TextStyle(color: _muted, height: 1.5),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton(
                                    onPressed: _retryManually,
                                    style: FilledButton.styleFrom(
                                      backgroundColor: _plum,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                    child: const TrText('حاولي مرة أخرى'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () => _finish(null),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: _gold,
                                      side: const BorderSide(color: _gold),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                    child: const TrText('إلغاء'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
  // Loading dove flies a forward loop: head always leads, sprite mirrors
  // smoothly in the turn, wings sync to speed, duration varies per lap.
  final _rng = math.Random();
  late final AnimationController _c =
      AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 3400),
        )
        ..addStatusListener((st) {
          if (st == AnimationStatus.completed && mounted) {
            _c.duration = Duration(milliseconds: 3000 + _rng.nextInt(1600));
            _c.forward(from: 0);
          }
        })
        ..forward();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Offset _loopAt(double u) {
    final ph = u * math.pi * 2;
    return Offset(
      46 * math.sin(ph) * (1 + 0.14 * math.cos(ph)),
      -24 * (1 - math.cos(ph)) * (0.88 + 0.12 * math.sin(ph)),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, __) {
      final t = _c.value;
      final u = t - 0.10 * math.sin(t * math.pi * 2) / (math.pi * 2);
      final pos = _loopAt(u);
      final tan =
          _loopAt((u + 0.004).clamp(0, 1)) - _loopAt((u - 0.004).clamp(0, 1));
      final flip = tan.dx.isNegative ? -1.0 : 1.0; // mirror only, never squeeze
      final pitch = math.atan2(tan.dy, tan.dx.abs());
      final rot = (pitch * 0.35 - 0.08 * math.sin(u * math.pi * 2)).clamp(
        -0.26,
        0.26,
      );
      final flapPhase = 11 * u + 1.4 * math.sin(u * math.pi * 2);
      const seq = [1, 2, 3, 2];
      final glide = u > 0.42 && u < 0.60;
      final p = (flapPhase * seq.length) % seq.length;
      final i = p.floor(), frac = p - i;
      final a = glide ? 4 : seq[i], b = glide ? 4 : seq[(i + 1) % seq.length];
      return Transform.translate(
        offset: Offset(
          pos.dx,
          pos.dy + 2.2 * math.sin(flapPhase * math.pi * 2),
        ),
        child: Transform.rotate(
          angle: rot,
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(flip, 1, 1),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Image.asset('assets/images/dove-frame-$a.png', height: 110),
                Opacity(
                  opacity: ((frac - 0.72) / 0.28).clamp(0.0, 1.0),
                  child: Image.asset(
                    'assets/images/dove-frame-$b.png',
                    height: 110,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Fetching overlay: flying dove (wing frames), reassurance texts that
/// rotate every few seconds in a different shuffled order each fetch,
/// and progress steps advancing while we wait.
class _FetchingOverlay extends StatefulWidget {
  const _FetchingOverlay({this.progress = 8, this.stageLabel = ''});
  final int progress;
  final String stageLabel;
  @override
  State<_FetchingOverlay> createState() => _FetchingOverlayState();
}

class _FetchingOverlayState extends State<_FetchingOverlay> {
  static const _texts = [
    'لحظات وبنجيب ليك القطعة بسعرها ومقاساتها',
    'بنفتش ليك في شي إن هسي، خليك معانا',
    'قربنا، بنتأكد من السعر والمقاسات المتوفرة',
    'قطعتك في الطريق، ثواني بس',
    'بنراجع الصورة واللون عشان توصلك زي ما اخترتيها',
    'أحياناً شي إن بياخد وقته، لكن بنجيبها ليك',
  ];
  static const _steps = ['فتح صفحة القطعة', 'قراءة السعر', 'المقاسات والألوان'];
  late final List<String> _order = List.of(_texts)..shuffle();
  int _i = 0;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(milliseconds: 2600), (_) {
      if (mounted) setState(() => _i++);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.progress >= 85 ? 2 : widget.progress >= 45 ? 1 : 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const _FlyingDove(),
        const SizedBox(height: 20),
        TrText(
          '${widget.progress}%',
          style: const TextStyle(
            color: _plum,
            fontSize: 30,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 220,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: widget.progress / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFF0E2D8),
              color: _gold,
            ),
          ),
        ),
        if (widget.stageLabel.isNotEmpty) ...[
          const SizedBox(height: 8),
          TrText(
            widget.stageLabel,
            style: const TextStyle(color: _plum, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: TrText(
            _order[_i % _order.length],
            key: ValueKey(_i),
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 15),
          ),
        ),
        const SizedBox(height: 22),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var k = 0; k < _steps.length; k++) ...[
              if (k > 0) const SizedBox(width: 18),
              Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: k <= step ? _plum : Colors.white,
                      border: Border.all(color: _gold),
                    ),
                    child: Icon(
                      k < step ? Icons.check : Icons.circle,
                      size: k < step ? 15 : 8,
                      color: k <= step ? Colors.white : _gold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TrText(
                    _steps[k],
                    style: TextStyle(
                      fontSize: 11,
                      color: k <= step ? _plum : _muted,
                      fontWeight: k == step ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }
}
