import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
void main() {
  test('241 points + 3 orders = silver everywhere', () {
    final st = Store()
      ..points = 241
      ..lifetimePoints = 241
      ..orders = [{'paymentStatus':'approved'},{'paymentStatus':'approved'},{'paymentStatus':'approved'}];
    final t = st.tier;
    expect(t.name, 'فضية');
    expect(st.tierName, t.name);
    expect(st.tierBenefit, t.benefit);
    expect(st.tierProgress, t.progress);
    expect(t.nextName, 'ذهبية');
    expect(t.pointsToNext, 1259);
    expect(t.ordersToNext, 5);
  });
  test('241 points, no orders = bronze', () {
    final st = Store()..points = 241..lifetimePoints = 241;
    expect(st.tier.name, 'برونزية');
    expect(st.tier.pointsToNext, 259);
  });
}
