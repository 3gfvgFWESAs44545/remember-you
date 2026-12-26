/// Where Remember You lives online: the project page, its guides and the
/// forms for bugs, ideas and questions.
library;

const _owner = '3gfvgFWESAs44545';
const _repository = 'remember-you';

/// The project's page on GitHub.
final projectPage = Uri.https('github.com', '/$_owner/$_repository');

/// Where to download the app, newest build first.
final downloadsLink = Uri.https('github.com', '/$_owner/$_repository/releases');

/// The same builds as [downloadsLink], for the app to read.
final releasesApi = Uri.https(
  'api.github.com',
  '/repos/$_owner/$_repository/releases',
);

/// The step-by-step guide to every part of the app.
final userGuideLink = Uri.https(
  'github.com',
  '/$_owner/$_repository/blob/main/docs/user-guide.md',
);

/// Where people chat about ideas and help each other.
final discussionsLink = Uri.https(
  'github.com',
  '/$_owner/$_repository/discussions',
);

/// What's planned next.
final roadmapLink = Uri.https(
  'github.com',
  '/$_owner/$_repository/blob/main/ROADMAP.md',
);

/// The issue forms in `.github/ISSUE_TEMPLATE`.
enum FeedbackForm {
  bug('bug_report.yml'),
  idea('feature_request.yml'),
  question('question.yml');

  const FeedbackForm(this.template);

  final String template;
}

/// Opens [form] on GitHub. A bug report starts with the app's [version]
/// filled in, so the person doesn't have to look it up.
Uri feedbackLink(FeedbackForm form, {String? version}) =>
    Uri.https('github.com', '/$_owner/$_repository/issues/new', {
      'template': form.template,
      if (form == FeedbackForm.bug && version != null && version.isNotEmpty)
        'app-version': version,
    });
