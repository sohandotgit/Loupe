# Pilcrow site

The marketing page for Pilcrow: one static HTML page, a stylesheet and a favicon, with no build step,
no scripts and no web fonts. It uses the app's Moon palette (`DesignSystem/Palette.swift`) and
follows the system's light or dark appearance.

The page is published with GitHub Pages from a separate public repository, because this one is
private. To update it, change the files here and copy `index.html`, `style.css` and `favicon.svg`
to that repository.

The download button opens the Gumroad product (pay what you want, $0 allowed), which delivers `releases/latest/download/Pilcrow.dmg` from that repository. The release
workflow (`.github/workflows/release.yml`) publishes a new `Pilcrow.dmg` there for each version tag.
The "Opening Pilcrow the first time" section is only needed while builds are ad-hoc signed; remove it
once releases are signed with a Developer ID and notarized.

Preview locally with `python3 -m http.server -d site` and open http://localhost:8000.
