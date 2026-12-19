import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/household/household_invite_page.dart';
import 'package:remember_you/features/household/household_members_page.dart';

void main() {
  testWidgets('joining instructions include the acceptance link and address', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: HouseholdInvitePage(repository: 'example-household/data'),
      ),
    );
    final inviteList = find
        .descendant(
          of: find.byType(ListView),
          matching: find.byType(Scrollable),
        )
        .first;
    final instructions = find.text('Copy joining instructions');
    await tester.scrollUntilVisible(instructions, 250, scrollable: inviteList);
    await tester.pumpAndSettle();
    await tester.tap(instructions);
    await tester.pumpAndSettle();
    expect(
      copied,
      contains('https://github.com/example-household/data/invitations'),
    );
    expect(copied, contains('Join an existing household'));
    expect(copied, contains('your own GitHub access token'));
    final address = find.text('Copy address only');
    await tester.scrollUntilVisible(address, 150, scrollable: inviteList);
    await tester.pumpAndSettle();
    await tester.tap(address);
    await tester.pumpAndSettle();
    expect(copied, 'example-household/data');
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
