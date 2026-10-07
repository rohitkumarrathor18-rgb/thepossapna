import 'package:flutter_test/flutter_test.dart';
import 'package:thepos/main.dart';

void main() {
  testWidgets('THE POS app launches', (WidgetTester tester) async {
    await tester.pumpWidget(const ThePosSystemApp());
    await tester.pumpAndSettle();
  });
}
