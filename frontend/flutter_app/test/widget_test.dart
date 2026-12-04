import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raahai/main.dart';

void main() {
  testWidgets('App launches and builds the router shell', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: RaahAiApp(),
      ),
    );

    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
