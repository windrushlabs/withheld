# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability in Withheld, please report it privately rather than opening a public GitHub issue:

- Use GitHub Security Advisories on `windrushlabs/withheld`, or
- Email `security@windrushlabs.com` with reproduction steps and impact details.

We will acknowledge receipt and coordinate a fix before public disclosure.

## Security Model & Host Application Responsibilities

Withheld is a mountable Rails Engine and relies on the host application for several safeguards:

1. **Authentication callbacks fail closed**: The review UI requires `config.authenticate` and the agent API requires `config.authenticate_api`. Until each is configured, its routes respond with `401 Unauthorized`.
2. **One gate for every document**: Withheld does not scope documents to a user. Anyone who passes `config.authenticate` can open, change, download, and delete every document, and anyone who passes `config.authenticate_api` can read every document's text. Grant access accordingly.
3. **The API can only suggest**: API clients can upload documents, read pages, words, and redactions, and create suggestions. Accepting, rejecting, and applying redactions happen only in the review UI.
4. **Originals and their text are stored**: The unredacted original stays in Active Storage, and each page's words and the text under each redaction stay in the database, until the document is deleted. Protect the storage service, the database, and their backups as you would the original files, and delete documents when they are no longer needed. Withheld filters the text and reasons of redactions from Rails' parameter logs, but the names of uploaded files are still logged.
5. **Uploaded PDFs are untrusted input**: Poppler and Tesseract parse every upload on your servers. Keep both up to date, limit upload size in your application or proxy, and run jobs with no more privileges than they need.
6. **HTTPS**: Always serve the mounted routes over HTTPS in production.

See the README's Limitations and Notice sections for what a redacted file does and does not carry over from its source.
