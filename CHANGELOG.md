# Changelog

All notable changes to Withheld are documented in this file.

## 0.0.1 - 2026-12-10

Initial release of Withheld, an MIT-licensed mountable Rails Engine for redacting PDFs.

### Added
- Upload PDFs and prepare page previews and word positions, with Tesseract OCR for scanned pages.
- Review UI that shows every page with its redaction boxes: find and redact text, accept or reject suggestions one at a time or all at once, draw, move, resize, and remove boxes with a pointer or the keyboard, preview the result, apply, and download the original and redacted PDFs.
- Agent API to upload documents, read their pages, words, and redactions, and suggest redactions by text or box.
- Burn-in that rebuilds each page from an image with accepted redactions painted in and checks every box in the output.
- `authenticate`, `authenticate_api`, `parent_controller`, and `ocr_languages` configuration.
