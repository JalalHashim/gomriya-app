import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
import 'package:gomriya/points.dart';

void main() {
  test('earn: 1pt per full 10 SAR of products, multipliers', () {
    expect(PointsRules.earned(241, 0), 24);
    expect(PointsRules.earned(241, 1), 24);
    expect(PointsRules.earned(241, 2), 36); // gold x1.5
    expect(PointsRules.earned(241, 3), 48); // gomriya x2
    expect(PointsRules.earned(9.99, 0), 0);
  });
  test('Jalal recalculation: 241 SAR / 3 confirmed orders', () {
    final st = Store()
      ..points = PointsRules.earned(241, 0)
      ..lifetimePoints = PointsRules.earned(241, 0)
      ..orders = [
        {'paymentStatus': 'approved'},
        {'paymentStatus': 'approved'},
        {'paymentStatus': 'approved'},
      ];
    expect(st.points, 24);
    expect(st.tier.name, 'فضية'); // by 3 orders, not 500 points
    expect(st.tier.nextName, 'ذهبية');
    expect(st.tier.pointsToNext, 1476);
    expect(st.tier.ordersToNext, 5);
  });
  test('tiers thresholds and coupons', () {
    expect(PointsRules.tierIndex(lifetimePoints: 0, confirmedOrders: 0), 0);
    expect(PointsRules.tierIndex(lifetimePoints: 500, confirmedOrders: 0), 1);
    expect(PointsRules.tierIndex(lifetimePoints: 0, confirmedOrders: 8), 2);
    expect(PointsRules.tierIndex(lifetimePoints: 4000, confirmedOrders: 0), 3);
    expect(PointsRules.tierIndex(lifetimePoints: 0, confirmedOrders: 20), 3);
    expect(PointsRules.tierCouponPercent, [5, 10, 15, 20]);
  });
  test('pending/cancelled orders do not count or earn', () {
    final st = Store()..orders = [
      {'paymentStatus': 'pending'},
      {'paymentStatus': 'rejected'},
      {'paymentStatus': 'approved', 'status': 'ملغي'},
    ];
    expect(st.qualifyingOrders, 0);
    expect(PointsRules.isConfirmed({'paymentStatus': 'pending'}), isFalse);
    expect(PointsRules.isCancelled({'paymentStatus': 'refunded'}), isTrue);
  });
  test('redeem coupon 5% capped at 50 SAR in cart maths', () {
    final st = Store()
      ..cart = [
        {'priceSar': 2000, 'qty': 1}
      ]
      ..coupon = PointsRules.redeemCode;
    expect(st.discountSar, 50);
    st.cart = [
      {'priceSar': 400, 'qty': 1}
    ];
    expect(st.discountSar, 20);
  });
}
