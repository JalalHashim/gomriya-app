import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/address_geo.dart';
import 'package:gomriya/coupons.dart';
import 'package:gomriya/points.dart';
import 'package:gomriya/referral.dart';

void main() {
  test('nominatim parse fills city district street', () {
    final g = parseNominatim({
      'address': {
        'city': 'أم درمان',
        'suburb': 'بانت',
        'road': 'شارع النيل',
        'house_number': '12',
        'country': 'السودان',
      }
    });
    expect(g.city, 'أم درمان');
    expect(g.district, 'بانت');
    expect(g.street, 'شارع النيل 12');
  });

  test('far warning Qatar GPS vs Sudan pin, none when near', () {
    final w = farAddressWarning(
      gpsLat: 25.2854, gpsLng: 51.5310, // Doha
      pinLat: 15.6445, pinLng: 32.4777, // Omdurman
      writtenCity: 'أم درمان', gpsCity: 'الدوحة', gpsCountry: 'قطر',
    );
    expect(w, contains('متأكدة'));
    expect(
      farAddressWarning(
        gpsLat: 15.645, gpsLng: 32.478,
        pinLat: 15.6445, pinLng: 32.4777,
        writtenCity: 'أم درمان', gpsCity: 'أم درمان',
      ),
      isNull,
    );
  });

  test('referral milestones and capped coupons', () {
    expect(ReferralRules.nextMilestone(3)?.code, 'REF20');
    expect(ReferralRules.nextMilestone(5)?.code, 'REF25');
    expect(ReferralRules.nextMilestone(10), isNull);
    expect(CouponRules.percentForCode('REF20'), 20);
    expect(CouponRules.percentForCode('REF25'), 25);
    expect(PointsRules.couponDiscountSar('REF20', 1000, 20), 60);
    expect(PointsRules.couponDiscountSar('REF25', 1000, 25), 80);
    expect(PointsRules.couponDiscountSar('REF20', 100, 20), 20);
  });
}
