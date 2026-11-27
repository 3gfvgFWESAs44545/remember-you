import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/household/household_members_page.dart';

void main() {
  testWidgets('members appear only after an explicit authenticated lookup', (
    tester,
  ) async {
    final submitted = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: HouseholdMembersPage(
          repository: 'example-household/data',
          loadMembers: (token) async {
            submitted.add(token);
            return [(login: 'sample-member', role: 'write')];
          },
        ),
      ),
    );
    expect(submitted, isEmpty);
    await tester.tap(find.text('Load members'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a GitHub access token.'), findsOneWidget);
    expect(submitted, isEmpty);
    await tester.enterText(find.byType(TextField), 'fictional-token');
    await tester.tap(find.text('Load members'));
    await tester.pumpAndSettle();
    expect(submitted, ['fictional-token']);
    expect(find.text('Members (1)'), findsOneWidget);
    expect(find.text('sample-member'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });
}
