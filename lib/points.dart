/// Single source of truth for Gomriya's simple points and membership.
/// App UI, cart maths and tests must use only these rules.
/// Admin mirrors the same numbers in admin/index.html (POINTS_RULES).
class PointsRules {
  /// Flat and easy to explain: every confirmed order earns 100 points,
  /// whatever its value. A rewarded referral also earns 100 points.
  static const pointsPerConfirmedOrder = 100;
  static const referralPoints = 100;

  /// 500 points = 10% off products, capped at 50 SAR.
  static const redeemPoints = 500;
  static const redeemPercent = 10;
  static const redeemCapSar = 50.0;
  static const redeemCode = 'PTS10';

  static const tierNames = ['برونزية', 'فضية', 'ذهبية', 'قُمرية'];

  /// Membership is by confirmed orders only: 0 / 3 / 8 / 20.
  static const tierOrders = [0, 3, 8, 20];

  /// One membership coupon per tier.
  static const tierCouponPercent = [5, 10, 15, 20];
  static const tierCouponCodes = ['TIER5', 'TIER10', 'TIER15', 'TIER20'];

  static int tierIndex({required int confirmedOrders}) {
    var idx = 0;
    for (var i = 1; i < tierNames.length; i++) {
      if (confirmedOrders >= tierOrders[i]) idx = i;
    }
    return idx;
  }

  /// Kept as a named helper so award code cannot reintroduce value maths.
  static int earnedForConfirmedOrder() => pointsPerConfirmedOrder;

  /// Fair one-time conversion from the old scheme. Old: 100 points bought
  /// 5% (cap 50). New: 500 points buy 10% (cap 50), so one old point is
  /// worth 2.5 new points. Round up so nobody loses value in migration.
  static int migratedBalance(int oldPoints) =>
      oldPoints <= 0 ? 0 : (oldPoints * 5 + 1) ~/ 2;

  static double couponDiscountSar(String? code, double productsSar, int percent) {
    final raw = productsSar * percent / 100;
    if (code == redeemCode && raw > redeemCapSar) return redeemCapSar;
    if (code == 'REF20' && raw > 60) return 60;
    if (code == 'REF25' && raw > 80) return 80;
    // Surprise-game coupons: margin-safe SAR caps per level.
    const gameCaps = {'GAME5': 20.0, 'GAME10': 30.0, 'GAME15': 40.0, 'GAME20': 50.0};
    final gameCap = gameCaps[code];
    if (gameCap != null && raw > gameCap) return gameCap;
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
