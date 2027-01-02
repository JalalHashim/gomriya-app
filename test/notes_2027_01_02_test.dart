import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/address_geo.dart';
import 'package:gomriya/points.dart';
import 'package:gomriya/i18n.dart';

void main() {
  test('tier by confirmed orders exact', () {
    expect(PointsRules.tierIndex(confirmedOrders: 2), 0);
    expect(PointsRules.tierIndex(confirmedOrders: 3), 1);
    expect(PointsRules.tierIndex(confirmedOrders: 9), 2);
    expect(PointsRules.tierIndex(confirmedOrders: 20), 3);
  });
  test('bigdatacloud parse', () {
    final g = parseBigDataCloud({'city': 'Doha', 'locality': 'Al Sadd', 'countryName': 'Qatar', 'localityInfo': {'informative': [{'name': 'Al Sadd', 'description': 'suburb'}]}});
    expect(g.city, 'Doha'); expect(g.district, 'Al Sadd');
  });
  test('english tokens SAR SDG qty', () {
    appLanguage.value = 'en';
    expect(tr('العدد 1 · 82 SAR'), contains('Quantity'));
    expect(tr('المجموع 100 SDG'), contains('Total'));
    expect(productTitle('فستان وردي'), 'SHEIN item');
    appLanguage.value = 'ar';
  });
}
