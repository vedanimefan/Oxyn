# Oxyn download site

Static GitHub Pages site. It loads the latest published release with the GitHub
API, renders direct download buttons for Android, Windows, macOS and Linux, and
shows the download counts GitHub reports for release assets.

No build step, API key or server is required.

## Local preview

```bash
python3 -m http.server 8080 --directory website
```

Open <http://localhost:8080>. The GitHub API allows 60 unauthenticated requests
per hour per IP; the page caches results in `sessionStorage` for ten minutes.

## Deployment

The `.github/workflows/pages.yml` workflow publishes this folder to GitHub Pages
on pushes to `main` or `anifox` that touch `website/`. In the repository, choose
**Settings → Pages → Build and deployment → GitHub Actions** once.

## Configuration

The page tries `Arct-Developments/Oxyn` first and then `vedanimefan/Oxyn`
(`REPOS` in `app.js`). Change `data-repo` on `<body>` in `index.html` and the
fallback list in `app.js` for a different repository.

Download counts come from GitHub's `download_count` field. They are fetched,
not tracked by this website, so they stay accurate across mirrors and direct
links.
