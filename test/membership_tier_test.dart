import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
void main() {
  test('3 confirmed orders = silver everywhere, points do not tier', () {
    final st = Store()
      ..points = 241
      ..orders = [{'paymentStatus':'approved'},{'paymentStatus':'approved'},{'paymentStatus':'approved'}];
    final t = st.tier;
    expect(t.name, 'فضية');
    expect(st.tierName, t.name);
    expect(t.nextName, 'ذهبية');
    expect(t.ordersToNext, 5);
  });
  test('many points, no orders = bronze', () {
    final st = Store()..points = 9999;
    expect(st.tier.name, 'برونزية');
    expect(st.tier.ordersToNext, 3);
  });
}
