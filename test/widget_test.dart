import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:browser/main.dart';

void main() {
  testWidgets('Browser app builds and shows address bar', (tester) async {
    await tester.pumpWidget(const BrowserApp());
    await tester.pump();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byIcon(Icons.refresh), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
  });
}
