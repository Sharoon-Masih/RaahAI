import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/main.dart';

void main() {
  testWidgets('App launches with blank placeholder', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: RaahAiApp(),
      ),
    );

    expect(find.text('RaahAI Frontend v2'), findsOneWidget);
  });
}
