/// Single source of truth for Gomriya points, tiers and coupons.
/// App UI, cart maths and tests must use only these rules.
/// Admin mirrors the same numbers in admin/index.html (POINTS_RULES).
class PointsRules {
  /// 1 point for every full 10 SAR of *products* value (shipping,
  /// service fee and coupon discount do not earn points).
  static const sarPerPoint = 10;

  /// Points are added only after payment is confirmed/completed,
  /// and deducted again if that order is cancelled/refunded/rejected.
  static const redeemPoints = 100;
  static const redeemPercent = 5;

  /// Clear cap: the 100-point coupon discounts 5% of products value,
  /// up to 50 SAR maximum.
  static const redeemCapSar = 50.0;
  static const redeemCode = 'PTS5';

  static const tierNames = ['برونزية', 'فضية', 'ذهبية', 'قُمرية'];

  /// Lifetime earned points needed (redeeming does not lower the tier).
  static const tierPoints = [0, 500, 1500, 4000];

  /// Confirmed/completed orders needed (either route reaches the tier).
  static const tierOrders = [0, 3, 8, 20];

  /// One membership coupon per tier: bronze 5, silver 10, gold 15,
  /// Gomriya 20 percent.
  static const tierCouponPercent = [5, 10, 15, 20];
  static const tierCouponCodes = ['TIER5', 'TIER10', 'TIER15', 'TIER20'];

  /// Earn multiplier by tier: gold x1.5, Gomriya x2.
  static const tierMultipliers = [1.0, 1.0, 1.5, 2.0];

  static int tierIndex({required int lifetimePoints, required int confirmedOrders}) {
    var idx = 0;
    for (var i = 1; i < tierNames.length; i++) {
      if (lifetimePoints >= tierPoints[i] || confirmedOrders >= tierOrders[i]) {
        idx = i;
      }
    }
    return idx;
  }

  /// Points earned for [productsSar] at [tier].
  /// Example: 241 SAR at bronze/silver = 24 points (241 ~/ 10).
  static int earned(double productsSar, int tier) {
    if (productsSar <= 0) return 0;
    final base = (productsSar / sarPerPoint).floor();
    return (base * tierMultipliers[tier.clamp(0, 3)]).floor();
  }

  static double couponDiscountSar(String? code, double productsSar, int percent) {
    final raw = productsSar * percent / 100;
    if (code == redeemCode && raw > redeemCapSar) return redeemCapSar;
    return raw;
  }

  static bool isConfirmed(Map<String, dynamic> order) {
    final ps = '${order['paymentStatus'] ?? order['payment_status'] ?? ''}'
        .toLowerCase();
    final st = '${order['status'] ?? ''}';
    if (isCancelled(order)) return false;
    return ps == 'approved' ||
        ps == 'confirmed' ||
        ps == 'completed' ||
        st.contains('تم تأكيد الدفع') ||
        st.contains('تم التسليم');
  }

  static bool isCancelled(Map<String, dynamic> order) {
    final ps = '${order['paymentStatus'] ?? order['payment_status'] ?? ''}'
        .toLowerCase();
    final st = '${order['status'] ?? ''}';
    return ps == 'rejected' ||
        ps == 'cancelled' ||
        ps == 'canceled' ||
        ps == 'refunded' ||
        st.contains('ملغي') ||
        st.contains('مرفوض') ||
        st.contains('مسترد');
  }

  /// Products value in SAR from stored order items, when available.
  static double productsSarOf(Map<String, dynamic> order) {
    final direct = order['productsSar'];
    if (direct is num && direct > 0) return direct.toDouble();
    for (final key in ['itemsData', 'items']) {
      final v = order[key];
      if (v is List) {
        var sum = 0.0;
        for (final it in v) {
          if (it is Map) {
            final price = it['priceSar'] ?? it['price_sar'] ?? it['price'];
            final qty = it['qty'] ?? it['quantity'] ?? 1;
            if (price is num && qty is num) sum += price * qty;
          }
        }
        if (sum > 0) return sum;
      }
    }
    return 0;
  }
}
