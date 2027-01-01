import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gomriya/main.dart';

void main() {
  testWidgets('address page renders (no grey screen) and saves', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await store.load();
    store.lat = double.nan; // corrupt stored coords must not break page
    store.lng = 999;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddressPage()),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(find.text('عنوان التوصيل'), findsWidgets);
    expect(
      find.textContaining('موقعي الحالي').evaluate().isNotEmpty ||
          find.textContaining('بنجيب موقعك').evaluate().isNotEmpty,
      isTrue,
    );
    expect(find.byIcon(Icons.add), findsOneWidget);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(mapTileTemplates.length, greaterThanOrEqualTo(2));

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));
    await tester.enterText(fields.at(0), 'أم درمان');
    await tester.enterText(fields.at(1), 'الثورة');
    await tester.enterText(fields.at(2), 'شارع الوادي، بيت 12');
    await tester.enterText(fields.at(3), 'جنب السوق');
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('حفظ العنوان'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
    expect(store.city, 'أم درمان');
    expect(store.district, 'الثورة');
    expect(store.lat!.isFinite, isTrue);
    expect(find.text('open'), findsOneWidget); // popped back
  });
}
