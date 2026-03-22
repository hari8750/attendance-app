# HTML Export

This project is built with Flutter Web. Its deployable web output is already a
hostable HTML package made of:

- `index.html`
- generated JavaScript bundles
- assets and manifest files

## Generate HTML package

Run:

```bash
./scripts/export_web_as_html.sh
```

Optional timestamp/custom suffix:

```bash
./scripts/export_web_as_html.sh 20260322-v1
```

Generated files are created under:

```text
html_export/
```

The export folder can be uploaded to normal static hosting that supports an
`index.html` entrypoint.

## Important

This is the correct HTML conversion for a Flutter web app. If you need the
entire app rewritten into hand-written HTML/CSS/JS source files, that is a
separate rebuild, not a direct conversion.
