import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/i18n.dart';

void main() {
  tearDown(() => appLanguage.value = 'ar');

  test('english translates exact and interpolated strings', () {
    appLanguage.value = 'en';
    expect(tr('الصقي رابط قطعتك من شي إن'), contains('SHEIN'));
    expect(tr('طلب رقم 123'), 'Order #123');
    expect(tr('مبروك! ربحتي كوبون WHEEL10 وطبقناه على سلتك.'), contains('WHEEL10'));
  });

  test('arabic stays unchanged', () {
    appLanguage.value = 'ar';
    expect(tr('طلب رقم 123'), 'طلب رقم 123');
  });

  test('dictionary has broad coverage', () {
    expect(enTranslations.length, greaterThan(650));
  });
}
