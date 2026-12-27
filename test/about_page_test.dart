import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember_you/app/design.dart';
import 'package:remember_you/app/project_links.dart';
import 'package:remember_you/features/settings/about_page.dart';
import 'package:remember_you/features/settings/help_pages.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: rememberYouTheme(), home: page));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  testWidgets('About shows the icon, version and what the app is for', (
    tester,
  ) async {
    await pump(tester, AboutRememberYouPage(version: Future.value('1.0.0')));
    expect(find.text('Remember You'), findsOneWidget);
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(find.textContaining('people and dates that matter'), findsOneWidget);
    expect(find.text('Thank you for being here'), findsOneWidget);
    expect(find.text('Open-source licences'), findsOneWidget);
  });

  testWidgets('Help opens the guide and each form on GitHub', (tester) async {
    final opened = <Uri>[];
    await pump(
      tester,
      HelpPage(
        version: Future.value('1.0.0'),
        openLink: (address) async {
          opened.add(address);
          return true;
        },
      ),
    );
    for (final title in [
      'User guide',
      'Ask a question',
      'Report a bug',
      'Suggest an idea',
    ]) {
      await tap(tester, title);
    }
    expect(opened, [
      userGuideLink,
      feedbackLink(FeedbackForm.question),
      feedbackLink(FeedbackForm.bug, version: '1.0.0'),
      feedbackLink(FeedbackForm.idea),
    ]);
    expect(opened[2].path, endsWith('/issues/new'));
    expect(opened[2].queryParameters, {
      'template': 'bug_report.yml',
      'app-version': '1.0.0',
    });
  });

  testWidgets('Get involved opens each page on GitHub', (tester) async {
    final opened = <Uri>[];
    await pump(
      tester,
      GetInvolvedPage(
        openLink: (address) async {
          opened.add(address);
          return true;
        },
      ),
    );
    for (final title in [
      'Join the conversation',
      'What’s coming next',
      'Remember You on GitHub',
    ]) {
      await tap(tester, title);
    }
    expect(opened, [discussionsLink, roadmapLink, projectPage]);
  });

  testWidgets('A link that cannot open shows its address', (tester) async {
    await pump(tester, GetInvolvedPage(openLink: (_) async => false));
    await tap(tester, 'Remember You on GitHub');
    expect(find.textContaining('in your browser'), findsOneWidget);
  });

  test('Only the bug form carries the version', () {
    expect(feedbackLink(FeedbackForm.idea, version: '1.0.0').queryParameters, {
      'template': 'feature_request.yml',
    });
  });
}
