import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/features/settings/about_page.dart';

void main() {
  testWidgets('About shows the icon, version and what the app is for', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberYouTheme(),
        home: AboutRememberYouPage(version: Future.value('1.0.0')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Remember You'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.textContaining('people and dates that matter'), findsOneWidget);
    expect(find.text('Open-source licences'), findsOneWidget);
  });
}
