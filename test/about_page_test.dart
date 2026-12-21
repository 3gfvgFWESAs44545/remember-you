import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/project_links.dart';
import 'package:remember_you/features/settings/about_page.dart';

void main() {
  // The page is a lazy list, so rows further down are built on scroll.
  Future<void> reveal(WidgetTester tester, String text) async {
    final row = find.text(text);
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
  }

  Future<List<Uri>> pumpAbout(WidgetTester tester, {bool opens = true}) async {
    final opened = <Uri>[];
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: rememberYouTheme(),
        home: AboutRememberYouPage(
          version: Future.value('1.0.0'),
          openLink: (address) async {
            opened.add(address);
            return opens;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    return opened;
  }

  testWidgets('About shows the icon, version and what the app is for', (
    tester,
  ) async {
    await pumpAbout(tester);
    expect(find.text('Remember You'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.textContaining('people and dates that matter'), findsOneWidget);
    expect(find.text('Thank you for being here'), findsOneWidget);
    await reveal(tester, 'Open-source licences');
    expect(find.text('Open-source licences'), findsOneWidget);
  });

  testWidgets('Report a bug opens the bug form with the version filled in', (
    tester,
  ) async {
    final opened = await pumpAbout(tester);
    await tester.tap(find.text('Report a bug'));
    await tester.pumpAndSettle();
    expect(opened.single.path, endsWith('/issues/new'));
    expect(opened.single.queryParameters, {
      'template': 'bug_report.yml',
      'app-version': '1.0.0',
    });
  });

  testWidgets('Each link opens its page on GitHub', (tester) async {
    final opened = await pumpAbout(tester);
    for (final title in [
      'Suggest an idea',
      'Ask a question',
      'User guide',
      'Join the conversation',
      'What’s coming next',
      'Remember You on GitHub',
    ]) {
      await reveal(tester, title);
      await tester.tap(find.text(title));
      await tester.pumpAndSettle();
    }
    expect(opened, [
      feedbackLink(FeedbackForm.idea),
      feedbackLink(FeedbackForm.question),
      userGuideLink,
      discussionsLink,
      roadmapLink,
      projectPage,
    ]);
  });

  testWidgets('A link that cannot open shows its address', (tester) async {
    await pumpAbout(tester, opens: false);
    await reveal(tester, 'Remember You on GitHub');
    await tester.tap(find.text('Remember You on GitHub'));
    await tester.pumpAndSettle();
    expect(find.textContaining('in your browser'), findsOneWidget);
  });

  test('Only the bug form carries the version', () {
    expect(feedbackLink(FeedbackForm.idea, version: '1.0.0').queryParameters, {
      'template': 'feature_request.yml',
    });
  });
}
