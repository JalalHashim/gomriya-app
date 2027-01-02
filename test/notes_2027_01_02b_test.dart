import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/address_geo.dart';
import 'package:gomriya/coupons.dart';
import 'package:gomriya/points.dart';

void main() {
  final main = File('lib/main.dart').readAsStringSync();
  final i18n = File('lib/i18n.dart').readAsStringSync();
  final policies = File('lib/policies.dart').readAsStringSync();

  test('clear X on search/fetch/referral inputs', () {
    expect(main, contains('clearSuffix(searchC)'));
    expect(main, contains('clearSuffix(codeC)'));
    expect(main, contains('Icons.close_rounded'));
  });

  test('back arrow physical + iOS swipe-back', () {
    expect(main, contains('backArrowIcon'));
    expect(main, contains('CupertinoPageTransitionsBuilder'));
  });

  test('no تقريبي price wording, delivery 10-15 everywhere', () {
    for (final src in [main, i18n, policies]) {
      expect(src, isNot(contains('تقريبي')));
      expect(src, isNot(contains('20 إلى 30')));
      expect(src, isNot(contains('20 to 30')));
    }
    expect(main, contains('10 إلى 15'));
  });

  test('learn Gomriya video placed home + account', () {
    expect(main, contains('LearnGomriyaPage'));
    expect(main, contains('assets/video/learn-gomriya.mp4'));
    expect(File('assets/video/learn-gomriya.mp4').existsSync(), isTrue);
  });

  test('sizes chips + guide merged, no separate guide tile', () {
    expect(main, contains('دليل القياس بالسنتيمتر'));
    expect(main, contains('sizeGuideTable()'));
  });

  test('landmark from nominatim + nearest overpass place/road', () {
    final g = parseNominatim({
      'name': 'سوق أم درمان',
      'address': {'city': 'أم درمان', 'suburb': 'الملازمين', 'road': 'شارع الأربعين', 'house_number': '12', 'amenity': 'سوق أم درمان'}
    });
    expect(g.street, 'شارع الأربعين 12');
    expect(g.landmark, 'سوق أم درمان');
    final raw = {'elements': [
      {'lat': 15.6450, 'lon': 32.4780, 'tags': {'name': 'مسجد النيلين', 'amenity': 'place_of_worship'}},
      {'center': {'lat': 15.6446, 'lon': 32.4778}, 'tags': {'name': 'شارع النيل', 'highway': 'primary'}},
    ]};
    expect(nearestOverpassName(raw, 15.6445, 32.4777, roads: false), 'مسجد النيلين');
    expect(nearestOverpassName(raw, 15.6445, 32.4777, roads: true), 'شارع النيل');
  });

  test('surprise game escalates, capped, admin odds, 60min', () {
    expect(SurpriseGame.percentForLevel(0), 5);
    expect(SurpriseGame.percentForLevel(3), 20);
    expect(SurpriseGame.percentForLevel(9), 20);
    expect(SurpriseGame.capForPercent(20), 50);
    expect(SurpriseGame.orderWindowMinutes, 60);
    expect(PointsRules.couponDiscountSar('GAME20', 1000, 20), 50);
    expect(PointsRules.couponDiscountSar('GAME5', 1000, 5), 20);
    const w = {'WHEEL5': 45, 'WHEEL10': 30, 'WHEEL15': 12, 'WHEEL20': 3, 'FREE300': 5, 'NONE': 5};
    expect(SurpriseGame.earnedPercent(3, w, 0), 5);
    expect(SurpriseGame.earnedPercent(0, w, 0), 5);
    expect(main, contains('وين وقفت القُمرية'));
    expect(main, contains('awardGameCoupon'));
  });
}
