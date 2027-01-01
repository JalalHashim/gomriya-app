import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/coupons.dart';
import 'package:gomriya/order_items.dart';
import 'package:gomriya/referral.dart';
import 'package:gomriya/resolver.dart';

void main() {
  group('coupon minimum spend', () {
    test('FREE300 blocked below 300, allowed at 300', () {
      expect(CouponRules.cartError('FREE300', 129), isNotNull);
      expect(CouponRules.cartError('FREE300', 299.9), isNotNull);
      expect(CouponRules.cartError('FREE300', 300), isNull);
      expect(CouponRules.cartError('GMR15', 10), isNull);
    });
    test('expiry capped to hours, not 711/1441', () {
      final now = DateTime(2027, 1, 1, 12);
      final capped = CouponRules.cappedExpiry(
        now.add(const Duration(hours: 1441)),
        now: now,
      );
      expect(capped.difference(now).inHours, CouponRules.maxExpiryHours);
      final drip = CouponDrip.fromJson({'expiry_hours': 9999});
      expect(drip.expiryHours, CouponRules.maxExpiryHours);
    });
    test('REF10 only when earned by referral', () {
      expect(CouponRules.percentForCode('REF10'), 10);
      expect(
        CouponRules.isEligible(
          {'code': 'REF10', 'title': 'دعوة صديقتك'},
          tierIndex: 0,
        ),
        isTrue,
      );
      expect(
        CouponRules.isEligible(
          {'code': 'REF10', 'title': 'عرض'},
          tierIndex: 0,
        ),
        isFalse,
      );
    });
  });

  group('order items clean parsing', () {
    test('legacy raw Dart-map string becomes clean items', () {
      final order = {
        'items':
            '[{id: a1, qty: 1, url: , name: عباية سوداء بتطريز ذهبي, '
            'size: XL, color: , image: assets/images/catalog/abayas-1.jpg, '
            'images: [], priceSar: 129, colorImage: }, '
            '{id: a1, qty: 1, url: , name: عباية سوداء بتطريز ذهبي, '
            'size: M, color: , image: assets/images/catalog/abayas-1.jpg, '
            'images: [], priceSar: 129, colorImage: }]',
      };
      final items = parseOrderItems(order);
      expect(items.length, 2);
      expect(items.first['name'], 'عباية سوداء بتطريز ذهبي');
      expect(items.first['size'], 'XL');
      expect(items.first['priceSar'], 129);
      final summary = orderItemsSummary(order);
      expect(summary.contains('{'), isFalse);
      expect(summary.contains('priceSar'), isFalse);
      expect(summary.contains('مقاس XL'), isTrue);
    });
    test('structured itemsData wins', () {
      final items = parseOrderItems({
        'itemsData': [
          {'name': 'فستان', 'size': 'L', 'color': 'أحمر', 'qty': 2},
        ],
        'items': 'raw {junk}',
      });
      expect(items.single['name'], 'فستان');
    });
  });

  group('referral rules', () {
    test('code format and normalization', () {
      expect(ReferralRules.isValidCode('GMR-7K2P9Q'), isTrue);
      expect(ReferralRules.normalizeCode('gmr7k2p9q'), 'GMR-7K2P9Q');
      expect(ReferralRules.isValidCode('GMR-000000'), isFalse);
      expect(ReferralRules.shareText('GMR-7K2P9Q').contains('10%'), isTrue);
    });
  });

  group('fetch progress', () {
    test('real stages move forward to 100', () {
      expect(fetchProgressPercent(stage: 'opening'), lessThan(25));
      expect(fetchProgressPercent(stage: 'page_loaded'), 45);
      expect(
        fetchProgressPercent(stage: 'extracting', attempts: 28),
        greaterThan(fetchProgressPercent(stage: 'extracting', attempts: 0)),
      );
      expect(fetchProgressPercent(stage: 'done'), 100);
    });
  });
}
