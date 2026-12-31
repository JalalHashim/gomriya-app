import 'package:flutter_test/flutter_test.dart';
import 'package:gomriya/main.dart';

void main() {
  testWidgets('splash shows', (tester) async {
    await tester.pumpWidget(const GomriyaApp());
    expect(find.text('ابدئي التسوق'), findsOneWidget);
  });
}
