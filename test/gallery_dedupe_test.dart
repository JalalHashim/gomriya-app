import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';

void main() {
  test('size variants of same photo collapse, distinct photos stay', () {
    final imgs = dedupeImages([
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/aa/abc123_thumbnail_405x552.jpg',
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/aa/abc123_thumbnail_220x293.jpg',
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/aa/abc123.jpg?imwidth=900',
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/bb/def456_thumbnail_405x552.jpg',
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/cc/ghi789_square_900x900.jpg',
      'https://img.ltwebstatic.com/images3_pi/2025/01/01/cc/ghi789.jpg',
    ]);
    expect(imgs.length, 3);
    expect(imgs[0], contains('abc123.jpg'));
    expect(imgs[1], contains('def456'));
    expect(imgs[2], contains('ghi789.jpg'));
  });
}
