import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/coupons.dart';

void main() {
  test('bronze cannot see or use silver TIER10 or seeded wheel', () {
    final rows = [
      {'code': 'GMR15', 'title': 'أهلاً بيك', 'used': false},
      {'code': 'TIER5', 'title': 'عضوية برونزية', 'used': false},
      {'code': 'TIER10', 'title': 'عضوية فضية', 'used': false},
      {'code': 'WHEEL10', 'title': 'عجلة قُمرية', 'used': false},
      {'code': 'WHEEL5', 'title': 'عجلة قُمرية — فزتي', 'used': false},
    ];
    expect(CouponRules.usableCount(rows, tierIndex: 0), 3);
    expect(CouponRules.isEligibleCode('TIER10', tierIndex: 0), isFalse);
    expect(CouponRules.isEligibleCode('TIER5', tierIndex: 0), isTrue);
  });
}
