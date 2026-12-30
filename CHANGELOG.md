# Changelog

Notable user-facing changes will be documented here.

This project uses GitHub Releases for official downloadable DMGs. The changelog gives a source-controlled summary of product, privacy, permission, and release-channel changes.

## Unreleased

## 2.2.0 - 2026-12-30

- Added a centered Quick Tour with animated guidance, editable shortcuts, and conflict warnings. Practice Capture Area and Capture Options, then open History to find both screenshots.
- Setup now opens Screen Recording settings directly and lets you drag the app icon into the list before running the first capture check.
- Fixed Homebrew publication on fresh runners by granting temporary trust to the ScreenshotMaxxing cask before validation. Packaging CI now tests this step before installing the app.
- Added a manual Build Beta workflow for signed, notarized test DMGs that install alongside the stable app.

## 2.1.0 - 2026-12-20

- Settings now shows all three keyboard shortcuts, both capture folders, login and mono audio export in one window. Changed shortcuts have a Reset button.
- Screenshot text starts at a readable size and grows as you type. Drag corners to scale the text, drag sides to wrap it, or choose Auto width. Empty labels are left out of saved and copied images.
- The screenshot editor now groups its tools in a compact title bar with light and dark appearances. Copy & Trash stays visible at narrow widths, and messages appear below the canvas.
- Added Command-Return for Copy & Trash and single-key tool shortcuts, including B for Blur and A for Arrow. Arrow remembers its own color and width and lets you drag either endpoint.
- Screenshot Undo now restores moved, resized, restyled and deleted marks. Switching tools clears the selection and shows one set of controls at a time.
- Fixed a Retina scaling issue that could put exported annotations in a different position from the preview.
- Refreshed the project website with light and dark screenshots of the editor, Settings and recording controls, a Homebrew install command and a new link preview image.

## 2.0.10 - 2026-12-19

- The screenshot editor opens while the image decodes. Copy & Trash hides the editor immediately, copies the screenshot first, and moves files to Trash in the background. If copying or cleanup fails, the editor returns with your edits.
- Added Homebrew installation through `benmkramer/tap/screenshotmaxxing`, using the official signed and notarized release DMG, and automated verified stable-release cask updates.

## 2.0.9 - 2026-10-04

- Fixed first-capture editor focus by deferring activation until after the menu bar app has been promoted and its window shown.

## 2.0.8 - 2026-08-23

- Added the native Space-key toggle between area and window targeting while selecting an area screenshot.

## 2.0.7 - 2026-07-04

- Fixed History deletion so deleting a capture whose original file is already missing also removes linked edited captures and trashes related local files that still exist.
- Fixed screenshot and video editor windows to promote the menu bar app before bringing captures or recordings to the front.
- Hardened the Release DMG workflow to mount the notarized DMG and verify the contained app signature and bundle versions before upload or publication.

## 2.0.6 - 2026-06-13

- Improved the project website download section with clearer latest-release metadata, GitHub Release links, and official-build signing/notarization context.
- Added compact History filters for capture type and date ranges that compose with search.
- Remember the last selected Capture Options pane so the panel reopens on Screenshot or Record.
- Clarified screenshot and video editor copy/save toolbar actions, including a visually distinct `Copy & Trash` action for copying to the clipboard before moving local capture files to Trash and removing History metadata.
- Added explicit History actions for missing local capture files, including metadata-only removal, storage-folder reveal, and copying the last known path.
- Changed screenshot blur annotations to render as pixelated mosaic blocks sampled from the underlying image colors.

## 2.0.5

- Open sourced the repository with MIT licensing guidance and added open-source readiness docs: privacy, contributing, security, support, architecture, changelog, agent instructions, and issue templates.
- Added a static project website with GitHub Pages deployment.
- Added rectangle and text annotation tools to the screenshot editor.
- Added a global keyboard shortcut for opening capture history.
- Fixed duplicate screenshot and video editor windows when reopening the same capture.
- Fixed capture deletion to move local files to Trash.
- Hardened local-secret ignores and enabled Xcode CI on pull requests.
- Documented local storage, Screen Recording permission, optional microphone audio, optional system audio, and blur/redaction limitations.

## 2.0.4

- Current public release version in the Xcode project.
- Official builds are distributed as signed and notarized Developer ID DMGs through GitHub Releases.

Earlier changes were tracked through the repository history and GitHub Releases.
