import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/features/household/household_invite_page.dart';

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
}
