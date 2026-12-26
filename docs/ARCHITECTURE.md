# Architecture

ScreenshotMaxxing is a local-first native macOS utility. It is built with Swift, SwiftUI, AppKit, SwiftData, CoreImage/CoreGraphics, AVFoundation, and ScreenCaptureKit.

## Product Boundaries

The app intentionally avoids accounts, telemetry, hosted screenshot libraries, subscriptions, and cloud sync. Captures, recordings, edits, thumbnails, and metadata stay on the user's Mac unless the user explicitly shares, copies, saves, backs up, or syncs them through macOS or another app.

Official distribution is a signed and notarized Developer ID DMG, installed manually or through the public Homebrew cask. Release mechanics are documented in [RELEASING.md](RELEASING.md).

## App Entry

- `ScreenshotMaxxingApp.swift` creates the SwiftUI app and installs the AppKit delegate.
- `AppDelegate.swift` owns the app-level controllers, menu actions, capture flow, recording flow, editor windows, history windows, preferences windows, and permission onboarding.
- `MenuBar/` owns the status item and menu structure.

The app is configured as an agent-style menu bar app with `LSUIElement`.

## Capture Flow

Screenshot capture code lives in `Capture/`.

- `CaptureController` invokes `/usr/sbin/screencapture` for area, window, and fullscreen screenshots.
- `CaptureMode` maps user-facing capture modes to file naming and `screencapture` arguments.
- `CaptureOptionsView` renders the Screenshot/Record chooser and capture-option controls.
- `FileLocations` creates local capture directories and unique file names.
- Successful captures are persisted through `CaptureMetadataStore` and then opened in the screenshot editor.

Screenshots are written to the local `originals/` folder.

## Recording Flow

Screen recording code also lives in `Capture/`.

- `RecordingController` uses ScreenCaptureKit to record area, window, or fullscreen video.
- `RecordingModels` defines recording modes, options, output containers, and recording results.
- `RecordingWindowSelectionController` handles window selection for recording.
- `RecordingToolbarWindowController` shows stop/restart controls while recording.
- `RecordingSelectionOverlays` draws the selected area focus overlay.
- `RecordingSettingsStore` persists the user's microphone and system-audio recording options, plus the last selected Capture Options pane.

Recordings are saved locally as MP4 or MOV files. Microphone-enabled recordings use MOV output. Video thumbnails are generated for local history.

## Editor Flow

Screenshot editing code lives in `Editor/`.

- `ScreenshotEditorWindowController` starts loading a `ScreenshotImage` off the main actor while creating the window. The editor enables its toolbar when the full-resolution preview is ready.
- `AppWindowPresenter` promotes the menu bar app and shows user-facing windows, then requests activation on the next main-queue turn. The deferred request skips windows that have been closed, hidden, or minimized.
- `ScreenshotEditorView` hosts the canvas and status messages. `ScreenshotEditorToolbar` supplies native title bar items, editor-local shortcuts and a single contextual settings row. The window retains its filename for window management even when the title is hidden.
- `ScreenshotEditorState` owns selection, the active tool and an in-memory history of up to 100 annotation changes. Continuous drags and slider adjustments each produce one undo step. `EditorSettingsStore` persists pen, highlighter and arrow styles. Older settings seed Arrow from Pen.
- `ImageCanvasGeometry` applies the preview inset when fitting the screenshot and mapping gestures to image coordinates. `ScreenshotPreviewImage` uses decoded pixel dimensions for this mapping so additional AppKit display representations cannot shift exported annotations. The inset, border, shadow and selection handles are preview-only.
- `Annotation` and `EditorTool` define supported annotations and tools.
- `TextBoxLayout` uses the canvas scale when creating a label. The label stores its font size and bounds in image pixels. Side handles set a fixed wrap width, corner handles scale the font and width together, and height follows the laid-out lines. `AnnotationTextView` hosts a plain AppKit text view for input. `AnnotationTextLayout` uses a separate TextKit stack per layout for measurement, preview and export. Empty drafts stay out of exports and undo snapshots.
- `ImageRenderer` bakes annotations into exported bitmap pixels.
- `EditorFileSaver` and `EditorClipboard` handle save/copy operations.

For screenshot Copy & Trash, the window controller immediately hides the editor and retains its state until the operation finishes. It reuses the original bytes for an unannotated single-frame PNG. Otherwise it renders the preview pixels and annotations off the main actor. If the clipboard changed during preparation, the editor reopens without replacing the newer contents. `EditorClipboard` writes PNG data immediately and supplies TIFF on demand from that PNG.

After a successful copy, `CaptureMetadataStore` passes only the capture's file paths to a background task for Trash operations. SwiftData deletion stays on the main actor and follows successful file cleanup. The controller closes the hidden window on success or restores it with a message on failure.

Blur annotations are rendered as pixelated mosaic blocks into exported pixels, but blur is an obscuration tool rather than certified irreversible redaction.

Video editing code lives in `Video/`.

- `VideoEditorWindowController` creates video editor windows.
- `VideoEditorView` owns the playback and editing UI.
- `VideoExporter` exports edited clips.
- `VideoMetadata` reads duration, dimensions, and thumbnails.
- `VideoSilenceDetector` supports audio-aware editing workflows.

## History And Persistence

- `Persistence/Capture.swift` is the SwiftData model for local capture metadata.
- `Persistence/CaptureMetadataStore.swift` creates, updates, and deletes capture metadata.
- `History/CaptureHistoryView.swift` renders local history.
- `History/CaptureHistoryData.swift` centralizes history display and file-deletion helpers.

Capture media files are stored outside SwiftData. SwiftData stores metadata and file paths.

Default file layout:

```text
~/Library/Application Support/ScreenshotMaxxing/Captures/
  originals/
  edited/
  thumbnails/
```

## Permissions

Permission onboarding lives in `Permissions/`.

- `ScreenCapturePermissionController` checks and requests Screen Recording permission.
- `DirectScreenAccessController` runs the first capture check after Screen Recording is granted.
- `AppPermissionController` aggregates permission state for onboarding.
- `QuickTourView` reuses shortcut registration from Settings. The capture orchestrator calls a per-request handler after saving. Only the expected area and Capture Options screenshots advance the tour and bypass the editor. Opening History completes the last step.
- `PermissionOnboardingView` and `PermissionOnboardingWindowController` present setup UI.

Microphone access is requested by `RecordingController` only when microphone recording is enabled.

## Preferences And Shortcuts

- `Preferences/` supplies the same compact Settings view to the menu bar window and SwiftUI Settings scene. The shortcut recorder displays Mac modifier symbols and keeps the full names for accessibility. Reset displays the shortcut returned by the registration callback, including after a conflict.
- `Shortcuts/HotKeyManager.swift` registers global keyboard shortcuts.
- `Shortcuts/ShortcutSettingsStore.swift` persists shortcut configuration.

Debug and Release builds use separate bundle identifiers so macOS permissions for local development do not collide with the official installed app.

## Release And Website

- `scripts/release-dmg.sh` builds the app, exports a Developer ID app, creates the DMG, and can notarize/staple it.
- `.github/workflows/prepare-release.yml` opens version bump PRs.
- `.github/workflows/release-dmg.yml` builds, signs, notarizes, uploads, and publishes release DMGs.
- `.github/workflows/update-homebrew.yml` runs after public release asset upload, or manually to retry an existing release. It uses `scripts/update-homebrew-cask.py` to verify the public asset and update only `Casks/screenshotmaxxing.rb` in `benmkramer/homebrew-tap`. Drafts and prereleases do not change the stable cask.
- `.github/workflows/homebrew-ci.yml` checks the updater's channel policy, checksum validation, bundle requirements, idempotency, and downgrade protection. It runs the publisher's `scripts/validate-homebrew-cask.sh` with temporary cask-only trust before testing installation and upgrades.
- `.github/workflows/deploy-site.yml` deploys the static website in `site/`.

The release path should keep signing and notary secrets out of the repository.
