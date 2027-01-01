import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';
void main() {
  testWidgets('category grid cards show title and price', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    final items = catalogue.where((p) => p.category == 'أطفال').toList();
    await t.pumpWidget(MaterialApp(home: CategoryPage(title: 'أطفال', products: items.isEmpty ? catalogue.take(4).toList() : items)));
    await t.pump(const Duration(milliseconds: 800));
    expect(find.byType(ProductCard), findsWidgets);
    expect(find.textContaining('ريال سعودي'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
