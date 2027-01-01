import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/apple_map.dart';

void main() {
  test('apple map span shrinks as zoom grows and stays bounded', () {
    expect(
      AppleMapController.spanMetersForZoom(17),
      lessThan(AppleMapController.spanMetersForZoom(15)),
    );
    expect(AppleMapController.spanMetersForZoom(19), greaterThanOrEqualTo(120));
    expect(
      AppleMapController.spanMetersForZoom(4),
      lessThanOrEqualTo(8000000),
    );
  });
}
