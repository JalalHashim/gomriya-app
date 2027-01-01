import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
void main() {
  test('seller name rejected, real colours kept', () {
    final out = sanitizeColorOptions([
      {'name': 'CHEN LIANGLING', 'image': 'https://x/seller.jpg'},
      {'name': 'Dusty Pink', 'image': 'https://img.shein.com/pink.jpg'},
      {'name': 'أسود', 'image': ''},
      {'name': 'Black', 'image': 'https://x/logo.png'},
      {'name': 'SHEIN CLUB', 'image': 'https://x/a.jpg'},
    ]);
    expect(out.map((e) => e['name']), ['Dusty Pink', 'أسود', 'Black']);
    expect(out.last['image'], ''); // broken swatch cleared, palette icon
  });
  test('promo/banner/trend/club images excluded from gallery', () {
    final out = dedupeImages([
      'https://img.shein.com/product1.jpg',
      'https://img.shein.com/promo-banner.jpg',
      'https://img.shein.com/trends/club.jpg',
      'https://img.shein.com/logo.png',
      'https://img.shein.com/product2.jpg',
    ]);
    expect(out.length, 2);
  });
}
