# ScreenshotMaxxing

ScreenshotMaxxing is a local-first native macOS capture utility. It lives in the menu bar, supports keyboard shortcuts, captures screenshots and screen recordings, opens captures in lightweight editors, supports adjustable pixelated blur-based obscuration for screenshots, and stores captures locally.

## First launch

Open System Settings from setup. Drag the app icon into the Screen & System Audio Recording list and turn on ScreenshotMaxxing. If it’s already listed, just turn it on. You can also use **+** to select the app. Relaunch if needed, then choose **Run Capture Check** and approve direct access if prompted.

After setup, the optional **Quick Tour** guides you through Capture Area, a second screenshot from Capture Options, and opening History. Practice screenshots save directly to local History. Open either one there to edit it. Click the keys at each step to change the shortcut. The app checks for duplicates, enabled macOS shortcuts, and registration failures, but other apps can share some shortcuts. Skip the tour or reopen it from the menu bar anytime.

## Features

- Area, window, and fullscreen screenshot capture.
- Area, window, and fullscreen video recording.
- Optional microphone and system-audio recording.
- Screenshot annotation, copy, save, and local edited-file output.
- Video playback and editing workflow.
- Local capture history with screenshots, recordings, and thumbnails.
- Configurable keyboard shortcuts.

## Screenshot editor

The editor follows the Mac’s light or dark appearance. All seven tools stay in the title bar. A second row shows settings for the active tool or selected mark. Switching tools leaves existing marks on the screenshot.

| Shortcut | Action |
| --- | --- |
| ⌘ Return | Copy the image, then move its capture files to Trash and remove it from History |
| B / A | Blur / Arrow |
| V / P / H | Select / Pen / Highlighter |
| R / T | Rectangle / Text |
| ⌘ Z | Undo the last annotation change |
| Delete | Remove the selected annotation |

These shortcuts apply in the screenshot editor and pause during text entry. With Arrow active, drag either end of a selected arrow to adjust its direction or length. Use Select to resize it with the bounding box.

The two other file actions keep the capture. The copy icon saves the edited image and copies it to the clipboard. The save icon saves the edited image, reveals it in Finder and copies its file path.

### Text labels

Press **T**, then click the screenshot and type. New labels aim for about 20 points on screen at the current zoom. The Size control shows the font size in image pixels. Zooming the editor leaves existing labels unchanged.

- The box grows as you type and wraps at the image edge. Return starts a new line.
- Drag out a box or drag a side handle to set the wrap width. Click **Auto width** to fit the words again.
- Drag a corner to scale the text and box together. Drag the border to move the label.
- Press Escape or click away to finish. Click a label with Text active or double-click it with Select to edit again. Empty labels are discarded.

## Settings

Choose **Settings…** in the menu bar or press **⌘,** while the app is active. Click a shortcut and press a new key combination. Escape cancels recording. Use Reset beside a changed shortcut, or press Delete while recording, to restore its default.

Use **Show in Finder** for either the original or edited captures folder. Open at login and mono audio export for edited videos are under General.

## Privacy

ScreenshotMaxxing is designed to work offline. It does not use accounts, subscriptions, usage tracking, hosted capture libraries, or cloud sync.

Captures, recordings, edits, thumbnails, and metadata stay on your Mac unless you explicitly share, copy, save, back up, or sync them through macOS or another app. See [PRIVACY.md](PRIVACY.md) for storage locations, permission behavior, and blur/redaction limitations.

## Distribution

Official builds are the signed and notarized DMGs published by Ben Kramer from this repository. The public [benmkramer/tap cask](https://github.com/benmkramer/homebrew-tap/blob/main/Casks/screenshotmaxxing.rb) installs the same official DMG, with its SHA-256 checked by Homebrew. Builds from forks, local source checkouts, or other distribution channels are unofficial and may have different code signing, notarization, update, or bundle identity behavior.

### Homebrew

Requires macOS 26.2 or later on Apple Silicon or Intel. After the cask is merged into the tap:

```sh
brew install --cask benmkramer/tap/screenshotmaxxing
open -a ScreenshotMaxxing
```

Quit the app before upgrading or uninstalling:

```sh
brew update
brew upgrade --cask benmkramer/tap/screenshotmaxxing
brew uninstall --cask benmkramer/tap/screenshotmaxxing
```

The cask follows stable releases only. Upgrades and normal uninstall preserve captures, local history, and preferences. The cask has no `zap` stanza. Homebrew uses the original release bundle identity, so macOS manages Screen Recording and optional Microphone permissions as usual.

If you already installed the DMG manually, quit the app and move only `/Applications/ScreenshotMaxxing.app` to Trash before installing the cask. Keep your data in `~/Library/Application Support/ScreenshotMaxxing/`. Homebrew refuses to overwrite an existing app by default.

Homebrew distribution is maintained using the setup in [docs/RELEASING.md](docs/RELEASING.md#homebrew-distribution).

## Branding And Forks

The MIT License grants broad rights to use, modify, and redistribute the code. Please do not present modified builds as official ScreenshotMaxxing releases or use the app name, icon, or release channels in a way that implies endorsement without permission.

## Documentation

- [Privacy](PRIVACY.md)
- [Contributing](CONTRIBUTING.md)
- [Support](SUPPORT.md)
- [Security](SECURITY.md)
- [Changelog](CHANGELOG.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Releasing](docs/RELEASING.md)
- [Product plan](docs/PRD.md)
- [Implementation plans](docs/plans/README.md)

## License

ScreenshotMaxxing is licensed under the MIT License. See [LICENSE](LICENSE).
