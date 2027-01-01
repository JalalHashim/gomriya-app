import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/splash_rotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('all splash rotation assets are bundled', () async {
    expect(splashImages, hasLength(4));
    expect(splashImages.toSet(), hasLength(splashImages.length));

    for (final asset in splashImages) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  test('random choice never repeats the previous splash image', () {
    for (var lastIndex = 0; lastIndex < splashImages.length; lastIndex++) {
      for (var seed = 0; seed < 100; seed++) {
        final index = chooseSplashIndex(
          imageCount: splashImages.length,
          lastIndex: lastIndex,
          random: math.Random(seed),
        );
        expect(index, inInclusiveRange(0, splashImages.length - 1));
        expect(index, isNot(lastIndex));
      }
    }
  });

  test(
    'selection persists last image and changes on the next launch',
    () async {
      SharedPreferences.setMockInitialValues({lastSplashIndexKey: 2});
      final prefs = await SharedPreferences.getInstance();

      final first = await selectAndPersistSplashIndex(
        preferences: prefs,
        random: math.Random(7),
      );
      expect(first, isNot(2));
      expect(prefs.getInt(lastSplashIndexKey), first);

      final second = await selectAndPersistSplashIndex(
        preferences: prefs,
        random: math.Random(8),
      );
      expect(second, isNot(first));
      expect(prefs.getInt(lastSplashIndexKey), second);
    },
  );

  test('missing or stale last index still returns a valid image', () {
    for (final lastIndex in <int?>[null, -1, 99]) {
      final index = chooseSplashIndex(
        imageCount: splashImages.length,
        lastIndex: lastIndex,
        random: math.Random(3),
      );
      expect(index, inInclusiveRange(0, splashImages.length - 1));
    }
  });
}
