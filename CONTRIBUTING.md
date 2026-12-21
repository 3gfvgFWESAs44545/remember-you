# Contributing to Remember You

Thanks for helping make Remember You better. You don’t need to write code to help: clear bug reports, ideas and corrections to the guides all make a difference.

## Report a bug

Use the [bug report form](https://github.com/3gfvgFWESAs44545/remember-you/issues/new?template=bug_report.yml). It asks for the steps to see the problem, your app version and your phone. Before you send it:

- Check you have the [latest version](https://github.com/3gfvgFWESAs44545/remember-you/releases/latest). The bug may already be fixed.
- Search the [open issues](https://github.com/3gfvgFWESAs44545/remember-you/issues). If it’s there, add a 👍 and any new details in a comment.
- Remove personal details, GitHub access tokens and backup passwords, including from screenshots.

## Suggest an idea

Use the [idea form](https://github.com/3gfvgFWESAs44545/remember-you/issues/new?template=feature_request.yml). Start with what you’re trying to do and what makes it hard today. That helps find the simplest change that solves it. The [roadmap](ROADMAP.md) shows what’s already planned.

## Ask a question

Check the [Quick start](docs/quick-start.md) and [User guide](docs/user-guide.md) first. If the answer isn’t there, [ask a question](https://github.com/3gfvgFWESAs44545/remember-you/issues/new?template=question.yml). A question often shows where a guide needs to be clearer. For tips and general chat, join the [Discussions](https://github.com/3gfvgFWESAs44545/remember-you/discussions).

## Report a security problem

Please report it privately, as the [security policy](SECURITY.md) explains, not in a public issue.

## Change the code or the guides

1. For anything bigger than a typo, open an issue first so we can agree on the approach before you spend time on it.
2. Fork the repository and create a branch from `main`.
3. Follow [Development](docs/development.md) to run the app. Before you open a pull request, run:

   ```sh
   flutter analyze
   flutter test
   ```

4. Open a pull request. Say what it changes and why, link the issue, and add before-and-after screenshots for anything you can see on screen.

A few house rules:

- **Use fictional data.** Screenshots, tests and sample data use made-up people and households. Never commit real names, tokens, signing keys or backup files.
- **Write like the app talks.** Keep wording short, friendly and plain. Name buttons and screens exactly as they appear, in bold.
- **Keep it offline-first.** Every feature has to work without a connection in personal mode.

By sending a change, you agree it can be shared under the project’s [licence](LICENSE.md).

## Be kind

Be patient and respectful with everyone here. Remember You is a small project looked after in spare time, so replies can take a few days.
