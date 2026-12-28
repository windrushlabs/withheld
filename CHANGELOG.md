# Changelog

All notable changes to Withheld are documented in this file.

## 0.0.2 - 2026-12-28

### Changed
- Withheld adds the `text` parameter and the reasons of API redactions to Rails' `filter_parameters`, so the text people search for is no longer written to request logs. This also filters any parameter named exactly `text` in the host application.

### Fixed
- Find and Redact and the API find a number typed one digit per box, as on IRS and USCIS forms, with or without its dashes.
- Pages that contain images are read with Tesseract even when they have some text of their own. Before, a stamp such as a Bates number or court header kept the rest of a scanned page from being searched. The PDF's own words and the words Tesseract reads are searched separately, so a misread word in one no longer hides a match in the other.
- Search ignores the style of quotes and dashes, and finds words that contain a soft hyphen or are split by a hyphen at the end of a line.
- Deleting a document while its pages are being prepared or its redactions applied no longer leaves the page images or redacted PDF in storage.

## 0.0.1 - 2026-12-10

Initial release of Withheld, an MIT-licensed mountable Rails Engine for redacting PDFs.

### Added
- Upload PDFs and prepare page previews and word positions, with Tesseract OCR for scanned pages.
- Review UI that shows every page with its redaction boxes: find and redact text, accept or reject suggestions one at a time or all at once, draw, move, resize, and remove boxes with a pointer or the keyboard, preview the result, apply, and download the original and redacted PDFs.
- Agent API to upload documents, read their pages, words, and redactions, and suggest redactions by text or box.
- Burn-in that rebuilds each page from an image with accepted redactions painted in and checks every box in the output.
- `authenticate`, `authenticate_api`, `parent_controller`, and `ocr_languages` configuration.
