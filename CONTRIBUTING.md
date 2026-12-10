# Contributing to Withheld

Bug reports, feature requests, and pull requests are welcome.

## Reporting Issues

- Search existing issues before opening a new one.
- Include your Ruby, Rails, Poppler, and Withheld versions, the steps to reproduce the problem, and what you expected to happen. Attach a PDF that shows the problem only if it contains nothing sensitive.
- Report security vulnerabilities privately as described in [SECURITY.md](SECURITY.md), never in a public issue.

## Development Setup

Withheld is tested against the dummy Rails app in `test/dummy`, which uses SQLite.

```sh
bundle install
RAILS_ENV=test bin/rails app:db:prepare
bin/rails test
```

The tests stub the Poppler and Tesseract commands, so neither needs to be installed to run them. To try the review UI, install Poppler, then run `bin/rails app:db:prepare` and `bin/rails server` and open `/withheld`.

## Pull Requests

- For anything beyond a small fix, open an issue first so we can agree on the approach.
- Keep each pull request focused on one change, and add or update tests for the behavior you change.
- Check a change to how pages are rendered, matched, or painted against real PDFs as well as the tests, and say in the pull request what you checked.
- Update `README.md` when you change documented behavior, and add a `CHANGELOG.md` entry for user-facing changes.
- Run the checks before submitting:

  ```sh
  bin/rubocop
  bundle exec brakeman --no-pager --force-scan --rails8 --path . --quiet
  bin/rails test
  ```

Development happens in a private repository, and this repository receives the `main` branch and release tags. We apply accepted pull requests there, credit you as the commit author, and publish the change here with the next release, so your pull request will be closed rather than merged.

## License

By contributing, you agree that your contributions are licensed under the [MIT License](MIT-LICENSE).
