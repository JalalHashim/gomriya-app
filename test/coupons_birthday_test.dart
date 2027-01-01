import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/coupons.dart';

void main() {
  test('birthday coupon only in window with DOB', () {
    expect(CouponRules.birthdayWindow(null).eligible, isFalse);
    final dob = DateTime(2000, 1, 8);
    // Day before and day after: NOT eligible. Birthday day only.
    expect(
      CouponRules.birthdayWindow(dob, now: DateTime(2027, 1, 7)).eligible,
      isFalse,
    );
    expect(
      CouponRules.birthdayWindow(dob, now: DateTime(2027, 1, 8)).eligible,
      isTrue,
    );
    expect(
      CouponRules.birthdayWindow(dob, now: DateTime(2027, 1, 9)).eligible,
      isFalse,
    );
    expect(CouponRules.birthdayCode(2027), 'BDAY20-2027');
    expect(CouponRules.percentForCode('BDAY20-2027'), 20);
  });
  test('birthday window across new year and leap day', () {
    expect(
      CouponRules.birthdayWindow(
        DateTime(2000, 1, 2),
        now: DateTime(2026, 12, 30),
      ).eligible,
      isFalse,
    );
    expect(
      CouponRules.birthdayWindow(
        DateTime(2000, 1, 1),
        now: DateTime(2027, 1, 1),
      ).eligible,
      isTrue,
    );
    expect(
      CouponRules.birthdayWindow(
        DateTime(2000, 2, 29),
        now: DateTime(2027, 2, 28),
      ).eligible,
      isTrue,
    );
  });
  test('coupon category status expiry from real row', () {
    final row = {
      'code': 'TIER10',
      'title': 'عضوية فضية',
      'used': false,
      'expires_at': '2027-01-10T00:00:00Z',
    };
    expect(CouponRules.categoryFor('TIER10', 'عضوية فضية'), 'العضوية');
    expect(CouponRules.categoryFor('BDAY20-2027'), 'عيد الميلاد');
    expect(CouponRules.statusFor(row, now: DateTime(2027, 1, 1)), 'active');
    expect(
      CouponRules.statusFor({...row, 'used': true}, now: DateTime(2027)),
      'used',
    );
    expect(CouponRules.statusFor(row, now: DateTime(2027, 2, 1)), 'expired');
    final dup = [
      row,
      {...row, 'expires_at': '2027-01-20T00:00:00Z'},
      {...row, 'code': 'GMR15', 'title': 'أهلاً بيك'},
      {...row, 'code': 'BDAY20', 'used': true},
      {...row, 'code': 'UNKNOWN9'},
    ];
    expect(CouponRules.dedupe(dup, now: DateTime(2027, 1, 1)).length, 4);
    expect(CouponRules.usableCount(dup, now: DateTime(2027, 1, 1), tierIndex: 1), 2);
    expect(
      CouponRules.expiryLabel(row, now: DateTime(2027, 1, 1)),
      contains('10/1/2027'),
    );
  });
}
