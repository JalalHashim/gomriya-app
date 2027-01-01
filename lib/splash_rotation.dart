import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// Splash artwork shown on launch. Every entry is bundled through the
/// `assets/images/` directory declared in pubspec.yaml.
const splashImages = <String>[
  'assets/images/splash-hero.webp',
  'assets/images/splash-nile.webp',
  'assets/images/splash-market.webp',
  'assets/images/splash-palms.webp',
];

const lastSplashIndexKey = 'gomriya_last_splash_index';

/// Chooses a splash image at random, excluding [lastIndex] whenever there is
/// more than one image. This guarantees consecutive launches never repeat the
/// same splash image.
int chooseSplashIndex({
  required int imageCount,
  int? lastIndex,
  math.Random? random,
}) {
  if (imageCount <= 0) {
    throw ArgumentError.value(imageCount, 'imageCount', 'must be positive');
  }
  if (imageCount == 1) return 0;

  final candidates = <int>[
    for (var i = 0; i < imageCount; i++)
      if (i != lastIndex) i,
  ];
  return candidates[(random ?? math.Random()).nextInt(candidates.length)];
}

/// Selects this launch's splash image and persists it as the last shown image
/// before the splash is rendered.
Future<int> selectAndPersistSplashIndex({
  SharedPreferences? preferences,
  math.Random? random,
}) async {
  final prefs = preferences ?? await SharedPreferences.getInstance();
  final last = prefs.getInt(lastSplashIndexKey);
  // Deterministic rotation: a different splash on every launch.
  final index = last == null
      ? chooseSplashIndex(imageCount: splashImages.length, random: random)
      : (last + 1) % splashImages.length;
  await prefs.setInt(lastSplashIndexKey, index);
  return index;
}
