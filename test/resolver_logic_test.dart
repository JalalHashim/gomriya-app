import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/resolver.dart';

void main() {
  test('jeans Item ID direct product page', () {
    expect(
      sheinUrlFor('74142521'),
      'https://www.shein.com/sa/product-p-74142521.html',
    );
    expect(expectedGoodsIdOf('74142521'), '74142521');
    expect(
      sheinUrlFor('Item ID: 74142521'),
      'https://www.shein.com/sa/product-p-74142521.html',
    );
  });
  test('product link strict id', () {
    const link =
        'https://www.shein.com/sa/Jeans-p-74142521.html?goods_id=74142521';
    expect(expectedGoodsIdOf(link), '74142521');
    expect(
      sheinUrlFor(link),
      'https://www.shein.com/sa/product-p-74142521.html',
    );
  });
  test('onelink loaded as-is for redirect', () {
    const link = 'https://onelink.shein.com/65/abc123';
    expect(sheinUrlFor(link), link);
    expect(expectedGoodsIdOf(link), isNull);
  });
  test('dress short code search, no id assumed', () {
    expect(sheinUrlFor('PQWRT53'), isNull); // short code hidden for now
    expect(expectedGoodsIdOf('PQWRT53'), isNull);
  });
  test('onelink final URL id extracted', () {
    const u =
        'https://m.shein.com/ar-en/Jeans-p-74142521-cat-1934.html?share_from=null';
    expect(goodsIdOf(u), '74142521');
    expect(sheinUrlFor(u), 'https://www.shein.com/sa/product-p-74142521.html');
  });
  test('code alternates', () {
    expect(shortCodeOf('PQWRT53'), 'PQWRT53');
    expect(codeSearchUrls('PQWRT53').length, greaterThan(2));
  });
  test('full share text extracts onelink only', () {
    const share =
        'بنطلون جينز واسع اكتشفي المزيد https://onelink.shein.com/65/6czfom7izkfa?shc=2_RzbCQUzmObk';
    expect(
      sheinUrlFor(share),
      'https://onelink.shein.com/65/6czfom7izkfa?shc=2_RzbCQUzmObk',
    );
    expect(expectedGoodsIdOf(share), isNull);
  });
  test('long browser product URL', () {
    const u =
        'https://m.shein.com/ar-en/Casual-Jeans-p-74142521-cat-1934.html?share_from=null&ref=m';
    expect(sheinUrlFor(u), 'https://www.shein.com/sa/product-p-74142521.html');
  });
  test('exact product accepted despite canonical mismatch', () {
    final d = <String, dynamic>{
      'title': 'Wide Leg Jeans',
      'image': '',
      'images': ['https://img.shein.com/jeans.jpg'],
      'priceSar': 72,
      'url': 'https://www.shein.com/sa/Jeans-p-74142521-cat-1934.html',
      'canonical': 'https://www.shein.com/us/product-p-99999999.html',
      'goodsId': '74142521',
    };
    expect(isAcceptableProductData(d, '74142521'), isTrue);
    expect(isAcceptableProductData(d, '12345678'), isFalse);
    expect(isAcceptableProductData({...d, 'priceSar': 0}, '74142521'), isFalse);
  });
  test('generic homepage rejected', () {
    expect(
      isProductData("SHEIN | Women's Fashion Online Shopping", 'x/logo.png'),
      isFalse,
    );
  });

  test('product slider/verify badge is not a challenge', () {
    expect(
      isStrictChallenge(
        url: 'https://www.shein.com/sa/product-p-74142521.html',
        visibleCaptcha: false,
        verifyText: true,
        hasProductData: true,
      ),
      isFalse,
    );
    expect(
      isStrictChallenge(
        url: 'https://www.shein.com/risk/challenge',
        visibleCaptcha: false,
        verifyText: false,
        hasProductData: false,
      ),
      isTrue,
    );
    expect(
      isStrictChallenge(
        url: 'https://www.shein.com/sa/product-p-74142521.html',
        visibleCaptcha: true,
        verifyText: true,
        hasProductData: false,
      ),
      isTrue,
    );
  });
  test('fetch budget fails fast, cache windows', () {
    expect(fetchBudget.inSeconds, lessThanOrEqualTo(45));
    expect(maxExtractAttempts, lessThanOrEqualTo(36));
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(cacheIsFresh(now - 60000, now), isTrue);
    expect(cacheIsFresh(now - 3600000, now), isFalse);
    expect(cacheIsUsableFallback(now - 3600000, now), isTrue);
    expect(cacheIsUsableFallback(now - 90000000, now), isFalse);
  });
  test('extract JS has no duplicate seg declaration (syntax regression)', () {
    final src = File('lib/resolver.dart').readAsStringSync();
    expect(src.contains('const seg = segAround();'), isTrue);
    expect(src.contains('let seg;'), isFalse);
    expect(src.contains('[class*="slider"]'), isFalse);
    expect(src.contains('document.documentElement.innerHTML'), isFalse);
  });
}
