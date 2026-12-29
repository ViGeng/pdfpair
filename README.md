# PDFPair

**PDFPair is a PDF translation tool for macOS.** Export the translation alone for reading or printing, or keep each original page beside its translation to check a deadline or compare a table.

![PDFPair shows a fictional payment notice with the original on the left and the translation on the right.](docs/images/translated-example.png)

PDFPair translates selectable text between English and Simplified Chinese. It also translates German into either language. You can try the built-in example offline or [connect your own service](#connect-a-translation-service).

## Install or upgrade

PDFPair 1.1.0 (build 10) requires macOS 14 or later on Apple silicon. Homebrew installs the app and both Finder Quick Actions from the [PDFPair cask](https://github.com/ViGeng/homebrew-tap/blob/main/Casks/pdfpair.rb).

```sh
brew install --cask vigeng/tap/pdfpair
open /Applications/PDFPair.app
```

For later releases, quit PDFPair and run the following command.

```sh
brew upgrade --cask vigeng/tap/pdfpair
```

**Upgrades keep your connection, permission, language and layout.** The app stores the server and model in macOS preferences. The API key stays in the local Keychain. macOS may ask you to authorize access again after an update.

You can also download the [DMG](https://github.com/ViGeng/pdfpair/releases/latest/download/PDFPair.dmg), [ZIP](https://github.com/ViGeng/pdfpair/releases/latest/download/PDFPair.zip) and [checksums](https://github.com/ViGeng/pdfpair/releases/latest/download/SHA256SUMS). The app is ad hoc signed and has not been notarized by Apple. Gatekeeper may require your approval.

If you installed an earlier version manually, keep a backup and move the app and its workflows out of their installation folders before switching to Homebrew. Builds through 1.0.0 had no saved server address. If you used one of those builds, set up the service once unless your configuration has already been migrated.

## Connect a translation service

Open **Connection** and enter the base URL, model ID and API key for an OpenAI-compatible Chat Completions service. For example, `https://api.example.org/v1` sends requests to `https://api.example.org/v1/chat/completions`. Include the provider's path prefix. PDFPair also accepts the full endpoint. Keep credentials out of the URL.

<img src="docs/images/connection.png" width="500" alt="The connection sheet shows a fictional server and model. The saved API key stays hidden.">

Choose **Save and Allow** to enable the app and Finder. **Test Connection** optionally sends a fictional sentence after you confirm. Changing only the model lets you leave the key field blank. A different base URL requires a new key. PDFPair stores keys separately by base URL. Use **Remove Key** before switching servers if you want to delete the previous server's key.

## Try the offline example

Choose **Offline Example**, then select a target language and layout. Click **Create Offline Example**. Choose a folder, then click **Open Translation**. The example uses a fictional payment notice and a built-in translation. It needs no account or network connection.

To run from source, use a Mac with Swift 6 and the macOS SDK.

```sh
xcrun swift run PDFPair
```

The interface starts in English. Use **App language** to switch to **简体中文**. PDFPair remembers your choice. **Translate to** controls the document language independently. The [Simplified Chinese guide](Guide.zh-Hans.md) covers installation and the first translation.

<p>
  <img src="docs/images/english-light.png" width="49%" alt="The English interface shows the PDF drop area and the translation languages.">
  <img src="docs/images/chinese-dark.png" width="49%" alt="The Simplified Chinese interface shows the offline example in dark mode.">
</p>

## Choose the layout

PDFPair starts with **Translation only**. The app and both Finder Quick Actions use the last layout you select in the app.

- In **Side by side**, each page shows the original on the left and its translation on the right, as in the example above.
- **Translation only** keeps the page order and visible page size, with one translated page per source page. [Preview the English example](docs/images/translation-only.png).

Both layouts keep the source intact. For example, translating `Rechnung.pdf` into English creates `Rechnung - en.pdf` or `Rechnung - en - translation.pdf`. If a name is taken, PDFPair adds a number. Pages without selectable text and blocks that cannot be laid out safely can retain original content. Check the warnings before relying on the result.

## Translate PDFs from Finder

1. Install PDFPair at `/Applications/PDFPair.app` and [configure a connection](#connect-a-translation-service).
2. Homebrew installs both workflows. For manual installation, double-click `Translate to English.workflow` and `Translate to Chinese.workflow` from the disk image or ZIP. Move the old `Translate PDF.workflow` out of `~/Library/Services/` if present.
3. Select one or more local PDFs in Finder. Right-click and choose **Quick Actions › Translate to English** or **Translate to Chinese**. If an action is missing, open **Quick Actions › Customize** and enable both actions. [Apple’s Finder guide](https://support.apple.com/guide/mac-help/perform-quick-actions-in-the-finder-on-mac-mchl97ff9142/mac) describes the menu.

Selecting either action starts translation immediately. PDFPair runs in the background even when its window is closed. The workflow first checks that every selection is a readable PDF file and rejects links. It then processes the PDFs in order and saves one new PDF beside each original. A duplicate filename gets a number. If translations fail, PDFPair reports the first failed position and keeps successful outputs. macOS may ask for permission to access the Keychain after an update.

To choose a different folder or see progress and layout warnings, open one PDF in the app. **Open With › PDFPair**, **Services › Translate PDF with PDFPair** and drag and drop only select the file. Check the target, layout and folder, then click **Translate**. **Retry** starts a new attempt.

## What to check in a translation

Each PDF can contain up to 300 pages and must be at most 64 MiB. The engine reads clear two-column layouts by column and tables by row. Images and annotations remain untranslated. Scans need a selectable text layer.

The engine preserves a short name in a bold, indented letterhead above a larger title near the top left of the page. Other layouts may still send names for translation. The client formats a standard German transfer request locally when the entire block matches the amount and deadline pattern, optionally followed by a payment reference using a document or invoice number. It sends instructions with extra conditions to the model for translation in full.

The client preserves recognized standalone postal lines, formal names and short time or power measurements locally. It formats common percentile headings locally. It keeps recognized German, English and Chinese dates together, including dates with only a year and month. For example, it converts `2030 年 5 月 15 日` to `15 May 2030` without asking the model to reorder numbers. The renderer verifies dates with the same formatter. The client checks the direction of explicit refunds near each amount and tests whether common phrases that remove a payment obligation keep their meaning. These rules cannot establish every role or condition. Treat every result as a reading aid and verify names, recipients, payment direction and deadlines against the source.

If a translation fails validation, PDFPair identifies the page where the service returned an unreadable reply or mismatched text blocks. When a single block fails, the message also gives its position on that page and identifies a problem with protected values, completeness or meaning. Block numbers follow extraction order and may differ from printed line numbers. PDFPair does not show the raw reply or save a failed translation.

## Privacy and ownership

PDFPair ships without a configured server or API key. After you allow a connection, clicking **Translate**, **Retry** or a Finder translation action sends extracted text and the API key to the saved service without a separate confirmation. Prefer HTTPS. With HTTP, others could read or change the data. Use a provider authorized to receive the documents you translate.

You can turn off **Allow remote translation** without deleting the key. Removing the key also revokes permission. A change to the server or model requires fresh approval. Saving a key does not test the connection. **Test Connection** asks separately before sending a fixed fictional sentence. The offline example works with remote translation disabled.

PDFPair checks each file and its destination before translation. It verifies the open file before and after reading, rejects replacement links and publishes the output by exclusive rename inside the verified folder. Finder checks the selection before processing and rechecks each input in turn. Cancellation cannot recall data already sent. Verify that every page translated successfully before relying on an export.

The connection test and document translation both send a direct POST to the selected endpoint. PairTransport uses the macOS system libcurl through CHTTP. Each request uses a fresh handle, skips proxies and refuses redirects. The client limits response bodies to 512 KiB and stops after 90 seconds of inactivity or 120 seconds overall.

PairCore defines sendable contracts. PairPDF owns extraction, geometry, coverage checks and rendering. PairTransport owns requests, mapping and response validation. A separate offline entry point accepts only the built-in example. Cancelling its folder picker or changing selection during the picker aborts that attempt. The app injects a deterministic translator for its synthetic demo only. Its fictional payment notice includes a signed credit, a total and an inclusive deadline. The example uses the same layout and renderer as a selected document. It never substitutes the demo for a user document.

## Development

Use Xcode command line tools with Swift 6. The app uses system frameworks and the macOS SDK’s libcurl. It has no external package dependencies.

```sh
xcrun swift build
xcrun swift test
xcrun swift test -c release --build-system swiftbuild --disable-xctest
xcrun swift-format lint --strict --recursive Sources/PDFPairApp Tests/PDFPairAppTests Packaging/Icon.swift
plutil -lint Packaging/Info.plist Packaging/*.lproj/ServicesMenu.strings
plutil -lint Packaging/*.workflow/Contents/{Info.plist,document.wflow} Packaging/*.workflow/Contents/Resources/*.lproj/ServicesMenu.strings
bash -n Packaging/build.sh
```

Tests use synthetic data, injected memory stores and test doubles. Transport tests also bind a temporary listener to IPv4 loopback to exercise real HTTP requests without contacting the lab. The end-to-end app tests replace only HTTP delivery, check both output languages, cancel during a request and run the connection test with the selected file removed. The snapshot test renders both interface languages in light and dark appearances under `.build/app-snapshots`. The Quick Action tests substitute a recording executable and verify the target and batch paths. Tests with injected clients cover authorization, partial failures and numbered output names. Test Finder activation, keyboard navigation and VoiceOver manually on an authorized Mac. An ad hoc build may require renewed permission for the local Keychain after an update.

The [changelog](CHANGELOG.md) records the manual Finder check for the build 5 workflow. The earlier build 4 trial used the installed app and the TUM service with eight synthetic German PDFs in both languages. Twelve translations passed on the first attempt. The English appointment and Chinese refund letter each needed one retry. Both attempts on the image-only document stopped as expected. None of the 16 initial opens produced a false file-change alert. The local comparison report and test PDFs are excluded from the repository.

### Verify the installed app

Both workflows call `/Applications/PDFPair.app/Contents/MacOS/PDFPair` directly with `--quick-translate`, a target code and the selected paths. A preview in a build directory does not update this executable. Check the main window title or run `plutil -extract CFBundleVersion raw -o - /Applications/PDFPair.app/Contents/Info.plist`. For an authorized manual test, use a fictional PDF in Finder and check the new file in the same folder. Repeat with the app closed.

The [build 9 trial](CHANGELOG.md) used both Finder actions with the installed app and the TUM service. Finder translated a fictional English notice into Simplified Chinese while PDFPair was open and a fictional Chinese notice into English after PDFPair quit. Each action saved one translated page beside the original on the first attempt. A separate offline test passed two PDFs to each workflow and produced four files.

## Continuous integration and releases

[GitHub Actions](https://github.com/ViGeng/pdfpair/actions/workflows/ci.yml) checks pull requests and pushes to main on an Apple silicon Mac. It runs lint, tests Debug and Release, checks the executable for arm64 support and verifies both archives. To release a tested commit, increment the version and build in `Packaging/Info.plist` and push a matching `vX.Y.Z` tag. The release job publishes the verified archives, Chinese guide and checksums. The [tap workflow](https://github.com/ViGeng/homebrew-tap/actions/workflows/update-pdfpair.yml) checks for stable releases hourly. It verifies the ZIP checksum before updating the cask. Maintainers can also run the workflow manually.

## Local packaging

From the repository root, run `Packaging/build.sh "$PWD/dist"` with a fresh destination. The script builds for the current Mac architecture, strips debug information, checks for development paths, generates the icon, signs ad hoc and tests both layouts in each demo language. The DMG and ZIP both include PDFPair.app and both optional translation workflows. The script verifies the disk image, checks the extracted app signature and compares both extracted workflows with their originals. It also writes SHA-256 checksums and the Chinese guide. The local trial targets Apple silicon. The process does not install or notarize the app. Gatekeeper may block an unnotarized copy. Do not weaken system protections.

The diagnostic mode refuses a demo with any rendering warning and writes a PDF only to redirected standard output. It accepts `zh` or `en` and an optional `--translation-only` flag. It accepts no input file or authentication argument. It bypasses GUI registration, Keychain and model construction. Use a fresh directory to protect existing files.

```sh
out=$(mktemp -d)
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf zh > "$out/zh.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en > "$out/en.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en --translation-only > "$out/en-only.pdf"
```
