# Withheld

[![Gem Version](https://img.shields.io/gem/v/withheld)](https://rubygems.org/gems/withheld)
[![Downloads](https://img.shields.io/gem/dt/withheld)](https://rubygems.org/gems/withheld)
[![CI](https://img.shields.io/github/actions/workflow/status/windrushlabs/withheld/ci.yml?branch=main&label=CI)](https://github.com/windrushlabs/withheld/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/github/license/windrushlabs/withheld)](MIT-LICENSE)

Withheld is an MIT-licensed, mountable Rails Engine for redacting PDFs. An agent or a person marks what to remove, a person reviews every mark, and Withheld rebuilds the document from page images with the accepted redactions painted into the pixels.

> **Early release:** Withheld is at version 0.0.x. Its API, configuration options, and database schema may change between releases without a deprecation period. Pin an exact version and test it thoroughly before relying on it to redact real documents.

It ships with a plain, self-contained review UI (no host bundler config required, working under both Sprockets and Propshaft) and a small JSON API for agents.

## Requirements

- Ruby `>= 3.3.0`
- Rails `~> 8.1` with Active Storage and Active Job
- [Poppler](https://poppler.freedesktop.org) command-line tools `pdftoppm`, `pdftotext`, `pdfinfo`, and `pdfimages` (required)
- [Tesseract](https://github.com/tesseract-ocr/tesseract) (optional): adds a searchable text layer to redacted PDFs and reads text from scanned pages

## Installation

Withheld stores files with Active Storage. If your application doesn't use it yet, run `bin/rails active_storage:install` first.

Add `withheld` to your application and install its migrations:

```bash
bundle add withheld
bin/rails withheld:install:migrations db:migrate
```

Mount the engine in `config/routes.rb`:

```ruby
mount Withheld::Engine => "/withheld"
```

Pages are prepared and redactions applied in Active Job jobs, so run a queue backend in production.

## Configuration

Create `config/initializers/withheld.rb`:

```ruby
Withheld.configure do |config|
  # Parent class for the review UI controllers.
  config.parent_controller = "ApplicationController"

  # Required for the review UI. Runs in the controller (or receives it if the lambda takes an argument).
  # Return a truthy value to allow the request; anything else responds with 401 unless you render or redirect.
  config.authenticate = -> { current_user&.admin? || redirect_to(main_app.login_path) }

  # Required for the agent API, with the same calling convention.
  config.authenticate_api = -> { ActiveSupport::SecurityUtils.secure_compare(request.authorization.to_s, "Bearer #{ENV.fetch("WITHHELD_API_TOKEN")}") }

  # Tesseract languages for OCR (default: "eng").
  config.ocr_languages = "eng+deu"
end
```

Both the UI and the API respond with 401 until their authentication is configured.

If your application sets a Content Security Policy, the review UI needs its nonce: the import map is an inline script, and Turbo adds an inline stylesheet for its progress bar. Set `content_security_policy_nonce_generator` and include both `script-src` and `style-src` in `content_security_policy_nonce_directives`, as the example Rails generates in `config/initializers/content_security_policy.rb` does. Without the nonce the scripts are blocked and the boxes are not drawn on the pages.

## Workflow

1. **Upload** a PDF in the UI or through the API.
2. **Prepare:** Withheld renders a preview of each page and reads its words, with Tesseract for pages that have no text layer or contain images.
3. **Suggest:** an agent (through the API) or a person (with Find and Redact) marks text or areas to remove. Every mark starts as a suggestion, except areas a person adds in the UI.
4. **Review:** a person accepts or rejects each suggestion and removes or adds boxes.
5. **Apply:** once every suggestion is resolved and at least one redaction is accepted, a person applies the redactions.
6. **Download** the redacted PDF. Changing a redaction afterwards discards it, so apply again.

## Agent API

The API lets an agent upload documents, read their text, and suggest redactions. It cannot accept suggestions or apply them: a person does that in the UI. Every response is JSON.

Upload a PDF (`title` is optional and defaults to the file name):

```bash
curl -X POST https://app.example.com/withheld/api/documents \
  -H "Authorization: Bearer $WITHHELD_API_TOKEN" \
  -F "file=@settlement.pdf" -F "title=Settlement Agreement"
```

Read a document. Poll until `status` is `ready` before suggesting redactions. Word and redaction coordinates are fractions of the page from its top-left corner, and page sizes are in points:

```bash
curl https://app.example.com/withheld/api/documents/1 -H "Authorization: Bearer $WITHHELD_API_TOKEN"
```

```json
{
  "id": 1, "title": "Settlement Agreement", "status": "ready", "failure_message": null,
  "pages": [
    { "number": 1, "width": 612.0, "height": 792.0, "text": "Social Security number 512-44-9087",
      "words": [ { "text": "Social", "line": 0, "x": 0.1, "y": 0.1, "width": 0.06, "height": 0.015 } ] }
  ],
  "redactions": [
    { "id": 7, "page": 1, "x": 0.61, "y": 0.1, "width": 0.12, "height": 0.015, "status": "suggested",
      "source": "agent", "category": "Government ID", "reason": "Social Security number", "text": "512-44-9087" }
  ]
}
```

Suggest redactions by text (every match on every page) or by box:

```bash
curl -X POST https://app.example.com/withheld/api/documents/1/redactions \
  -H "Authorization: Bearer $WITHHELD_API_TOKEN" -H "Content-Type: application/json" \
  -d '{ "redactions": [
        { "text": "512-44-9087", "category": "Government ID", "reason": "Social Security number" },
        { "page": 2, "x": 0.1, "y": 0.2, "width": 0.3, "height": 0.02, "category": "Signature", "reason": "Handwritten signature" }
      ] }'
```

The response lists the suggestions it created under `redactions` and any text items it found nowhere in the document under `unmatched`. If any item is invalid, nothing is saved and the response is a 422 with an `error` message.

## How Burn-In Works

- Every page is rendered to an image at 200 DPI.
- Each accepted box is painted into the pixels with a small margin around it.
- The output PDF is built only from those images, so the source's text, metadata, bookmarks, attachments, and form data are not carried over. When Tesseract is installed, it adds a text layer read from the painted images.
- Each box is checked in the output before the file is saved.

## Limitations

- Pages become images, so redacted files are larger than the original, and their text is only selectable when Tesseract adds an OCR layer.
- OCR text is approximate. On a scanned form, a number typed one digit per box is often misread, so search can miss it.
- Each change in the review screen reloads the whole document, so review slows down on long documents. At 100 pages, accepting, rejecting, or moving a box takes about a second.
- The size of a box can hint at the length of what it hides.
- Suggestions can miss things. Text inside scans and images is read only when Tesseract is installed, and a phrase that runs from one page to the next is not matched. Review every page before sharing a redacted file.
- MySQL is untested.

## Notice

Withheld is provided "as is", without warranty of any kind, under the [MIT License](MIT-LICENSE). Windrush Labs and Withheld's contributors make no guarantee that a file redacted with Withheld is free of sensitive content.

## Contributing

Bug reports and pull requests are welcome on [GitHub](https://github.com/windrushlabs/withheld). See [CONTRIBUTING.md](CONTRIBUTING.md) for setup and the checks to run, and report security vulnerabilities privately as described in [SECURITY.md](SECURITY.md).

## License

Released under the [MIT License](MIT-LICENSE).

The review UI bundles these libraries, each under its own license:

- **Turbo (v8.0.23)**: MIT License — [vendor/assets/javascripts/withheld/vendor/LICENSE-turbo-MIT.txt](vendor/assets/javascripts/withheld/vendor/LICENSE-turbo-MIT.txt)
- **Stimulus (v3.2.1)**: MIT License — [vendor/assets/javascripts/withheld/vendor/LICENSE-stimulus-MIT.txt](vendor/assets/javascripts/withheld/vendor/LICENSE-stimulus-MIT.txt)
