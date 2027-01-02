import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
import 'package:gomriya/points.dart';

void main() {
  test('simple points: 100 per confirmed order and referral', () {
    expect(PointsRules.earnedForConfirmedOrder(), 100);
    expect(PointsRules.referralPoints, 100);
    expect(PointsRules.redeemPoints, 500);
    expect(PointsRules.redeemPercent, 10);
    expect(PointsRules.redeemCapSar, 50);
  });
  test('membership by confirmed orders only 0/3/8/20', () {
    expect(PointsRules.tierIndex(confirmedOrders: 0), 0);
    expect(PointsRules.tierIndex(confirmedOrders: 2), 0);
    expect(PointsRules.tierIndex(confirmedOrders: 3), 1);
    expect(PointsRules.tierIndex(confirmedOrders: 8), 2);
    expect(PointsRules.tierIndex(confirmedOrders: 20), 3);
    final st = Store()
      ..points = 9999
      ..orders = [
        {'paymentStatus': 'approved'},
        {'paymentStatus': 'approved'},
        {'paymentStatus': 'approved'},
      ];
    expect(st.tier.name, 'فضية');
    expect(st.tier.ordersToNext, 5);
  });
  test('fair migration x2.5 rounded up', () {
    expect(PointsRules.migratedBalance(0), 0);
    expect(PointsRules.migratedBalance(100), 250);
    expect(PointsRules.migratedBalance(241), 603);
    expect(PointsRules.migratedBalance(1), 3);
  });
  test('pending/cancelled orders do not count', () {
    final st = Store()..orders = [
      {'paymentStatus': 'pending'},
      {'paymentStatus': 'rejected'},
      {'paymentStatus': 'approved', 'status': 'ملغي'},
    ];
    expect(st.qualifyingOrders, 0);
  });
  test('redeem coupon 10% capped at 50 SAR', () {
    final st = Store()
      ..cart = [
        {'priceSar': 2000, 'qty': 1}
      ]
      ..coupon = PointsRules.redeemCode;
    expect(st.discountSar, 50);
    st.cart = [
      {'priceSar': 400, 'qty': 1}
    ];
    expect(st.discountSar, 40);
  });
}
