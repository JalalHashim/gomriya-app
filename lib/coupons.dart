/// Pure coupon rules shared by the store, coupons page and tests.
class CouponRules {
  static const birthdayPercent = 20;
  static const birthdayWindowDays = 0; // birthday day only

  static String birthdayCode(int year) => 'BDAY20-$year';

  static bool isBirthdayCode(String code) =>
      code == 'BDAY20' || RegExp(r'^BDAY20-\d{4}$').hasMatch(code);

  static int percentForCode(String code) {
    if (isBirthdayCode(code)) return birthdayPercent;
    return const {
          'GMR15': 15,
          'FREE300': 0,
          'PTS10': 10,
          'PTS5': 5,
          'WHEEL5': 5,
          'WHEEL10': 10,
          'WHEEL15': 15,
          'WHEEL20': 20,
          'TIER5': 5,
          'TIER10': 10,
          'TIER15': 15,
          'TIER20': 20,
          'REF10': 10,
          'REF20': 20,
          'REF25': 25,
          'GAME5': 5,
          'GAME10': 10,
          'GAME15': 15,
          'GAME20': 20,
        }[code] ??
        0;
  }

  static bool isKnownCode(String code) =>
      isBirthdayCode(code) ||
      const {
        'GMR15',
        'FREE300',
        'PTS10',
        'PTS5',
        'WHEEL5',
        'WHEEL10',
        'WHEEL15',
        'WHEEL20',
        'TIER5',
        'TIER10',
        'TIER15',
        'TIER20',
        'REF10',
        'REF20',
        'REF25',
        'GAME5',
        'GAME10',
        'GAME15',
        'GAME20',
      }.contains(code);

  static String categoryFor(String code, [String title = '']) {
    if (isBirthdayCode(code) || title.contains('ميلاد')) return 'عيد الميلاد';
    if (code.startsWith('TIER') || title.contains('عضوية')) return 'العضوية';
    if (code.startsWith('PTS') || title.contains('نقاط')) return 'النقاط';
    if (code.startsWith('GAME') || code.startsWith('WHEEL') || title.contains('عجلة') || title.contains('لعبة')) {
      return 'عجلة ومفاجآت';
    }
    if (code.startsWith('REF') || title.contains('دعوة')) return 'الدعوات';
    if (code == 'FREE300' || title.contains('شحن')) return 'الشحن';
    if (code == 'GMR15' || title.contains('أهلاً')) return 'الترحيب';
    return 'عروض قُمرية';
  }

  /// active / used / expired, from the real database row.
  static String statusFor(Map<String, dynamic> row, {DateTime? now}) {
    if (row['used'] == true) return 'used';
    final exp = DateTime.tryParse('${row['expires_at'] ?? ''}');
    if (exp != null && exp.isBefore(now ?? DateTime.now())) return 'expired';
    return 'active';
  }

  static String statusLabel(String status) => switch (status) {
    'used' => 'مستعمل',
    'expired' => 'منتهي',
    _ => 'جاهز للاستعمال',
  };

  static DateTime _birthdayInYear(DateTime dob, int year) {
    // 29 Feb birthdays are celebrated on 28 Feb in non-leap years.
    final lastDay = DateTime(year, dob.month + 1, 0).day;
    return DateTime(year, dob.month, dob.day.clamp(1, lastDay));
  }

  /// The birthday coupon is granted ONLY on the customer's actual
  /// birthday date (registered DOB), once per birthday year, expiring at
  /// the end of that day. It cannot be added or used on any other day.
  static ({
    bool eligible,
    int year,
    DateTime? expiresAt,
    DateTime? nextBirthday,
  })
  birthdayWindow(DateTime? dob, {DateTime? now}) {
    if (dob == null) {
      return (eligible: false, year: 0, expiresAt: null, nextBirthday: null);
    }
    final today = now ?? DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    for (final year in [today.year - 1, today.year, today.year + 1]) {
      final b = _birthdayInYear(dob, year);
      final start = b.subtract(const Duration(days: birthdayWindowDays));
      final end = b.add(const Duration(days: birthdayWindowDays + 1));
      if (!day.isBefore(start) && day.isBefore(end)) {
        return (eligible: true, year: year, expiresAt: end, nextBirthday: b);
      }
    }
    var next = _birthdayInYear(dob, today.year);
    if (next.isBefore(day)) next = _birthdayInYear(dob, today.year + 1);
    return (
      eligible: false,
      year: next.year,
      expiresAt: null,
      nextBirthday: next,
    );
  }

  /// One visible coupon per code+status: duplicate DB rows (seeded or
  /// granted more than once) collapse to the latest-expiring row, so the
  /// account count always equals the coupons actually shown.
  static List<Map<String, dynamic>> dedupe(
    List<Map<String, dynamic>> rows, {
    DateTime? now,
  }) {
    final best = <String, Map<String, dynamic>>{};
    for (final r in rows) {
      final key = '${r['code']}|${statusFor(r, now: now)}';
      final prev = best[key];
      if (prev == null ||
          '${r['expires_at'] ?? ''}'.compareTo('${prev['expires_at'] ?? ''}') >
              0) {
        best[key] = r;
      }
    }
    return best.values.toList();
  }

  /// Earned eligibility: welcome coupons for everyone; membership coupon
  /// ONLY for the customer's current tier; wheel coupons ONLY when really
  /// won (marked at grant time); points coupon only when redeemed.
  /// Seeded/unearned rows are hidden and never counted or applied.
  static bool isEligible(
    Map<String, dynamic> row, {
    required int tierIndex,
  }) {
    final code = '${row['code']}';
    final title = '${row['title'] ?? ''}';
    if (code == 'GMR15' || code == 'FREE300') return true;
    if (isBirthdayCode(code)) return true; // window filtered by caller
    if (code.startsWith('TIER')) {
      const codes = ['TIER5', 'TIER10', 'TIER15', 'TIER20'];
      return code == codes[tierIndex.clamp(0, 3)];
    }
    if (code.startsWith('WHEEL') || code.startsWith('GAME')) return title.contains('فزتي');
    if (code == 'PTS10' || code == 'PTS5') return title.contains('نقاطك');
    if (code.startsWith('REF')) return title.contains('دعوة');
    return false;
  }

  static bool isEligibleCode(String code, {required int tierIndex}) {
    if (code.startsWith('TIER')) {
      const codes = ['TIER5', 'TIER10', 'TIER15', 'TIER20'];
      return code == codes[tierIndex.clamp(0, 3)];
    }
    return isKnownCode(code);
  }

  /// Real usable coupons: active, eligible, deduped. This is the only
  /// number shown as the coupon count, and it equals the visible list.
  static int usableCount(
    List<Map<String, dynamic>> rows, {
    DateTime? now,
    int tierIndex = 0,
  }) => dedupe(rows, now: now)
      .where(
        (r) =>
            statusFor(r, now: now) == 'active' &&
            isEligible(r, tierIndex: tierIndex),
      )
      .length;

  /// Minimum products value (SAR) before a coupon may be applied.
  static double minSpendSar(String code) => code == 'FREE300' ? 300 : 0;

  /// Cart-level eligibility: a coupon with a minimum spend can never be
  /// applied (or kept applied) below that spend. Returns an Arabic
  /// error for the customer, or null when the cart qualifies.
  static String? cartError(String code, double cartSar) {
    final min = minSpendSar(code);
    if (min > 0 && cartSar < min) {
      final left = (min - cartSar).ceil();
      return 'هذا الكوبون لطلب ${min.toInt()} ريال فأكثر، باقي ليك $left ريال في سلتك';
    }
    return null;
  }

  /// Incentive coupons live for hours, never weeks: any stored expiry
  /// further out than this is pulled back (old seeded rows showed
  /// 711/1441-hour countdowns on device).
  static const maxExpiryHours = 72;

  static DateTime cappedExpiry(DateTime expiresAt, {DateTime? now}) {
    final cap = (now ?? DateTime.now()).add(
      const Duration(hours: maxExpiryHours),
    );
    return expiresAt.isAfter(cap) ? cap : expiresAt;
  }

  static String benefitFor(String code, int percent) {
    if (code == 'FREE300') return 'شحن مجاني لطلب فوق 300 ريال';
    if (code == 'REF10') return 'خصم 10% على قيمة القطع، هدية دعوة صديقتك';
    if (code == 'REF20') return 'خصم 20% على قيمة القطع بحد أقصى 60 ريالاً، مكافأة دعوة 5 صديقات';
    if (code == 'REF25') return 'خصم 25% على قيمة القطع بحد أقصى 80 ريالاً، مكافأة دعوة 10 صديقات';
    if (code == 'PTS10') return 'خصم 10% على قيمة القطع، بحد أقصى 50 ريالاً';
    if (code == 'PTS5') return 'خصم 5% على قيمة القطع، بحد أقصى 50 ريالاً';
    if (isBirthdayCode(code)) return 'خصم 20% على قيمة القطع في عيد ميلادك';
    if (code.startsWith('GAME')) {
      return 'خصم $percent% على قيمة القطع بحد أقصى ${SurpriseGame.capForPercent(percent)} ريالاً، لو طلبتي خلال 60 دقيقة';
    }
    if (percent > 0) return 'خصم $percent% على قيمة القطع';
    return 'عرض خاص في حسابك';
  }

  static String expiryLabel(Map<String, dynamic> row, {DateTime? now}) {
    final status = statusFor(row, now: now);
    if (status == 'used') return 'استُعمل';
    final exp = DateTime.tryParse('${row['expires_at'] ?? ''}');
    if (exp == null) return 'بدون تاريخ انتهاء';
    final today = now ?? DateTime.now();
    final days = DateTime(
      exp.year,
      exp.month,
      exp.day,
    ).difference(DateTime(today.year, today.month, today.day)).inDays;
    final date = '${exp.day}/${exp.month}/${exp.year}';
    if (status == 'expired') return 'انتهى في $date';
    if (days <= 0) return 'ينتهي اليوم ($date)';
    if (days == 1) return 'ينتهي بكرة ($date)';
    return 'ينتهي بعد $days يوماً ($date)';
  }
}


/// Coupon drip: incentives appear one at a time, after a delay or a
/// period of browsing without ordering, to entice — never all together.
/// All numbers are admin-configurable via app_config.coupon_drip.
class CouponDrip {
  const CouponDrip({
    this.welcomeDelayDays = 1,
    this.shippingDelayDays = 4,
    this.tierDelayDays = 7,
    this.inactivityDays = 3,
    this.expiryHours = 48,
  });
  final int welcomeDelayDays;
  final int shippingDelayDays;
  final int tierDelayDays;
  final int inactivityDays;
  final int expiryHours;

  factory CouponDrip.fromJson(Object? v) {
    if (v is! Map) return const CouponDrip();
    int n(String k, int d) => (v[k] as num?)?.toInt() ?? d;
    return CouponDrip(
      welcomeDelayDays: n('welcome_delay_days', 1),
      shippingDelayDays: n('shipping_delay_days', 4),
      tierDelayDays: n('tier_delay_days', 7),
      inactivityDays: n('inactivity_days', 3),
      expiryHours: n('expiry_hours', n('expiry_days', 2) * 24).clamp(1, CouponRules.maxExpiryHours),
    );
  }

  int delayFor(String code) => switch (code) {
    'GMR15' => welcomeDelayDays,
    'FREE300' => shippingDelayDays,
    _ => tierDelayDays,
  };

  /// Due when account is old enough OR she has browsed without ordering
  /// for the inactivity period, and no other incentive is active.
  bool due(
    String code, {
    required int accountAgeDays,
    required int daysSinceLastOrder,
    required bool hasActiveIncentive,
  }) {
    if (hasActiveIncentive) return false;
    return accountAgeDays >= delayFor(code) ||
        daysSinceLastOrder >= inactivityDays;
  }
}


/// Live countdown text for a coupon expiry (hours:minutes:seconds).
String couponCountdownLabel(Map<String, dynamic> row, {DateTime? now}) {
  final exp = DateTime.tryParse('${row['expires_at'] ?? ''}');
  if (exp == null) return 'بدون تاريخ انتهاء';
  final left = exp.difference(now ?? DateTime.now());
  if (left.isNegative) return 'انتهى';
  final h = left.inHours;
  final m = left.inMinutes.remainder(60).toString().padLeft(2, '0');
  final sec = left.inSeconds.remainder(60).toString().padLeft(2, '0');
  return 'ينتهي بعد $h:$m:$sec';
}


/// Temu-style logical win mechanic, repeatable and escalating:
/// the dove perches on one of three branches, the branches shuffle,
/// and choosing the branch she actually landed on earns the coupon.
/// Each win raises the level (5% -> 10% -> 15% -> 20%), always capped
/// in SAR so the margin is protected, and the coupon lives 60 minutes
/// so ordering inside the hour keeps the extra discount. Admin odds
/// (app_config.wheel weights) cap how high a level can pay out.
class SurpriseGame {
  static const percents = [5, 10, 15, 20];
  static const capsSar = [20, 30, 40, 50];
  static const orderWindowMinutes = 60;

  static int percentForLevel(int level) =>
      percents[level.clamp(0, percents.length - 1)];
  static int capForLevel(int level) => capsSar[level.clamp(0, capsSar.length - 1)];
  static int capForPercent(int percent) {
    final i = percents.indexOf(percent);
    return i < 0 ? 50 : capsSar[i];
  }
  static String codeForLevel(int level) => 'GAME${percentForLevel(level)}';

  /// Admin odds roll -> highest percent allowed to pay this time.
  /// NONE still allows the entry level so a correct choice always wins
  /// something; rarer weights unlock the escalated levels.
  static int adminCapPercent(Map<String, int> weights, int roll) {
    final total = weights.values.fold(0, (a, b) => a + b);
    if (total <= 0) return 5;
    var r = roll.abs() % total;
    for (final e in weights.entries) {
      if (r < e.value) {
        return switch (e.key) {
          'WHEEL20' => 20,
          'WHEEL15' => 15,
          'WHEEL10' => 10,
          _ => 5,
        };
      }
      r -= e.value;
    }
    return 5;
  }

  /// Earned level percent, limited by the admin-odds cap.
  static int earnedPercent(int level, Map<String, int> weights, int roll) {
    final want = percentForLevel(level);
    final cap = adminCapPercent(weights, roll);
    return want < cap ? want : cap;
  }

  static String codeForPercent(int percent) => 'GAME$percent';
}
