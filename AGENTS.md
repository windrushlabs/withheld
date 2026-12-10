# Agent Instructions

Withheld is an MIT-licensed, mountable Rails Engine gem (`isolate_namespace Withheld`) for redacting PDFs.

## Repositories

- Development happens in the private `windrushlabs/withheld_internal` (`origin`): branches, PRs, reviews, and issues.
- `windrushlabs/withheld` is the public repo the gemspec links to. It never receives internal history: each release the user asks for goes there as one new commit on its `main`, made with `git commit-tree` from the internal release tag's tree, whose only parent is the previous public release commit (none for the first), tagged with the version. Before pushing, confirm `git merge-base <new commit> origin/main` finds no common commit. Never push internal commits, branches, or PRs there, and push nothing to RubyGems until the user asks for a release.

## Stack & Conventions

- Ruby 4.0.10, Rails ~> 8.1, Active Storage, Active Job.
- MIT-friendly runtime dependencies only. Poppler (GPL) and Tesseract run only as external command-line programs the host installs; never link a GPL or AGPL library (MuPDF, Ghostscript, HexaPDF).
- Poppler is required. Tesseract is optional, and everything must work without it.
- The redacted PDF is built only from page images that already have the redactions painted in. Never copy text, metadata, or objects from the source PDF into it, and never build its text layer from the source's own words: the searchable layer comes from Tesseract reading the painted images.
- Every apply re-renders the output and checks each redaction's pixels (`RedactedPdf#verify!`). Don't weaken or skip that check.
- Render pages and read words with `-cropbox`, so previews, word boxes, and output share one coordinate space. Redactions are stored as fractions of the page measured from its top-left corner.
- A redaction changes only while its document's row is locked and editable, so an apply never misses one. Keep that when adding a way to create or change redactions.
- A queue can run a job twice or late. A job does its slow work first, then publishes under the document's row lock only if the document is still in the state that work started from (`pending` for extraction; `applying` with the same accepted boxes for apply). Keep that shape for any new job.
- Text matches are widened past Poppler's word boxes (`Page::OVERHANG`) because slanted letters overhang them. Don't shrink a match back to the word boxes, and check a change to that rule against real italic text: a lone letter, a two-letter line, a short heading with a line under it, and sideways text.
- The API only creates suggestions. Applying is a person's decision in the UI.
- Business rules live in models, not service objects.
- Tests stub the shell-out (`Open3.capture3`) with canned output; no test or CI step may need Poppler or Tesseract installed. Check real output by hand with the tools installed.
- Make no claim anywhere public (docs, UI, release notes) that redaction is guaranteed, complete, compliant, certified, or legally sufficient. The README's Notice only disclaims.
- Keep the engine UI self-contained (no host bundler config, working under both Sprockets and Propshaft).

## Review UI

- Plain CSS (`wh-` classes, `--wh-` tokens, light and dark) and Stimulus controllers as ES modules, loaded through the engine's own importmap in the layout. Add every new asset to `withheld_importmap_json` and to the Sprockets precompile list in `lib/withheld/engine.rb`.
- The server owns redaction state. Accept, Reject, Remove, Find and Redact, and Apply are ordinary forms that redirect back to the document, and Turbo morphs the page in place (`turbo-refresh-method`). Drawing, moving, and resizing send JSON from `review_controller.js` and then refresh the same way. Don't keep a client-side copy of the redaction list.
- The review controller saves one box change at a time. From the start of a save until the refresh after it has rendered (`this.saving`), it takes no other edit and holds back every form submit, so nothing acts on boxes the page hasn't caught up with. It remembers only the last button pressed during the save (`afterSave`) and clicks it after that refresh, if the button is still on the page and its form would send the same request as when it was pressed. Don't queue saves or write unsaved geometry into the `data-` attributes.
- Selection, draw mode, and preview live only in the review controller, which reapplies them after each render (`sync`).
- Boxes are placed from their `data-x`, `data-y`, `data-width`, and `data-height` attributes by the controller, not with inline `style` attributes, so a host's strict Content Security Policy doesn't break them.
- The Find and Redact form is `data-turbo-permanent` so a refresh never clears text the reader has typed; it keeps the last search after submitting.
- Flashes carry `data-turbo-permanent` and a unique id so a morph refresh or the status poll never removes one before the reader dismisses it.
- Check UI changes in a real browser at 1440px and 390px in both color schemes, with the dummy app (`bin/rails app:db:prepare`, then `bin/rails server`).

## Checks

- RuboCop: `bin/rubocop`
- Brakeman: `bundle exec brakeman --no-pager --force-scan --rails8 --path . --quiet`
- Focused test file: `bin/rails test test/models/withheld/page_test.rb`
