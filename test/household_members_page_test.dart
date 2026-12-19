import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/household/household_invite_page.dart';
import 'package:remember_you/features/household/household_members_page.dart';

void main() {
  testWidgets('invites are by household code only', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HouseholdInvitePage(repository: 'example-household/data'),
      ),
    );
    expect(find.text('Show QR code'), findsOneWidget);
    expect(find.text('Copy household code'), findsOneWidget);
    expect(find.textContaining('GitHub username'), findsNothing);
    expect(find.text('Copy joining instructions'), findsNothing);
  });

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
