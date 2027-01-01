import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
import 'package:gomriya/splash_rotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('SAR price keeps exact decimals', () {
    expect(fmtSar(75.31), '75.31');
    expect(fmtSar(77), '77.00');
    expect(fmtSar(1234.5), '1,234.50');
  });
  test('catalogue products carry SHEIN goods id and url', () {
    expect(catalogue.every((p) => p.goodsId.isNotEmpty), isTrue);
    expect(catalogue.every((p) => p.sheinUrl.contains(p.goodsId)), isTrue);
  });
  test('curated category images are distinct in first nine', () {
    for (final cat in ['أحذية', 'شنط', 'إكسسوارات', 'عبايات', 'فساتين', 'أطفال']) {
      final items = curatedSheinPool.where((e) => e.$3 == cat).take(9);
      final assets = items.map(curatedAsset).toSet();
      expect(assets.length, items.length, reason: cat);
    }
  });
  test('splash changes every launch sequentially', () async {
    SharedPreferences.setMockInitialValues({lastSplashIndexKey: 0});
    expect(await selectAndPersistSplashIndex(), 1);
    expect(await selectAndPersistSplashIndex(), 2);
    expect(await selectAndPersistSplashIndex(), 3);
    expect(await selectAndPersistSplashIndex(), 0);
  });
}
