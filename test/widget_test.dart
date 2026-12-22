import 'package:flutter_test/flutter_test.dart';
import 'package:focus_garden/main.dart';

void main() {
  testWidgets('Focus Garden shows the timer', (tester) async {
    await tester.pumpWidget(const FocusGardenApp());
    expect(find.text('🌱 Focus Garden'), findsOneWidget);
    expect(find.text('25 min'), findsOneWidget);
  });
}
