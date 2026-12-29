# PDFPair

**PDFPair is a PDF translation tool for macOS.** Export the translation alone for reading or printing, or keep each original page beside its translation to check a deadline or compare a table.

![PDFPair shows a fictional payment notice with the original on the left and the translation on the right.](docs/images/translated-example.png)

PDFPair translates selectable text between English and Simplified Chinese. It also translates German into either language. It requires macOS 14 or later. **The public build includes an offline example.** Translating your own documents requires an [authorized lab build](#configure-an-authorized-lab-build).

### Download PDFPair 1.0.0 (build 9)

The [GitHub release](https://github.com/ViGeng/pdfpair/releases/tag/v1.0.0) includes a [disk image](https://github.com/ViGeng/pdfpair/releases/download/v1.0.0/PDFPair.dmg), a [ZIP archive](https://github.com/ViGeng/pdfpair/releases/download/v1.0.0/PDFPair.zip) and [SHA-256 checksums](https://github.com/ViGeng/pdfpair/releases/download/v1.0.0/SHA256SUMS) for Apple silicon Macs. The app is ad hoc signed and has not been notarized by Apple.

**The public download only runs the built-in example.** It does not contain a lab server address. Skip the API key and Finder setup unless you have an authorized build. If you already use a configured copy in Applications, keep it in place. Replacing it with the public app disables online translation in both the app and Finder.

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

1. Install the [configured app](#configure-an-authorized-lab-build) at `/Applications/PDFPair.app`. In **Connection**, check the destination and terms. Choose **Save and Allow** for a new key. If you have a saved key, turn on **Allow remote translation**.
2. Install both `Translate to English.workflow` and `Translate to Chinese.workflow` from the disk image or ZIP. Double-click each workflow and choose **Install**, or copy them to `~/Library/Services/`. If you are upgrading, move the old `Translate PDF.workflow` out of that folder.
3. Select one or more local PDFs in Finder. Right-click and choose **Quick Actions › Translate to English** or **Translate to Chinese**. If an action is missing, open **Quick Actions › Customize** and enable both actions. [Apple’s Finder guide](https://support.apple.com/guide/mac-help/perform-quick-actions-in-the-finder-on-mac-mchl97ff9142/mac) describes the menu.

Selecting either action starts translation immediately. PDFPair runs in the background even when its window is closed. The workflow first checks that every selection is a readable PDF file and rejects links. It then processes the PDFs in order and saves one new PDF beside each original. A duplicate filename gets a number. If translations fail, PDFPair reports the first failed position and keeps successful outputs. macOS may ask for permission to access the Keychain after an update.

To choose a different folder or see progress and layout warnings, open one PDF in the app. **Open With › PDFPair**, **Services › Translate PDF with PDFPair** and drag and drop only select the file. Check the target, layout and folder, then click **Translate**. **Retry** starts a new attempt.

## What to check in a translation

Each PDF can contain up to 300 pages and must be at most 64 MiB. The engine reads clear two-column layouts by column and tables by row. Images and annotations remain untranslated. Scans need a selectable text layer.

The engine preserves a short name in a bold, indented letterhead above a larger title near the top left of the page. Other layouts may still send names for translation. The client formats a standard German transfer request locally when the entire block matches the amount and deadline pattern, optionally followed by a payment reference using a document or invoice number. It sends instructions with extra conditions to the model for translation in full.

The client preserves recognized standalone postal lines, formal names and short time or power measurements locally. It formats common percentile headings locally. It keeps recognized German, English and Chinese dates together, including dates with only a year and month. For example, it converts `2030 年 5 月 15 日` to `15 May 2030` without asking the model to reorder numbers. The renderer verifies dates with the same formatter. The client checks the direction of explicit refunds near each amount and tests whether common phrases that remove a payment obligation keep their meaning. These rules cannot establish every role or condition. Treat every result as a reading aid and verify names, recipients, payment direction and deadlines against the source.

If a translation fails validation, PDFPair identifies the page where the service returned an unreadable reply or mismatched text blocks. When a single block fails, the message also gives its position on that page and identifies a problem with protected values, completeness or meaning. Block numbers follow extraction order and may differ from printed line numbers. PDFPair does not show the raw reply or save a failed translation.

## Configure an authorized lab build

The repository omits the private server address. The default destination is `http://pdfpair.invalid/v1`, and the transport rejects delivery to that placeholder. For an authorized TUM build, create the ignored file `Sources/CHTTP/LocalEndpoint.h` before compiling. Define `PDFPAIR_BASE_URL` as a quoted HTTP base URL ending in `/v1` for the approved server. The client appends `/chat/completions` and requests `qwen4`. Keep credentials out of the header. Rebuild from a clean build directory after changing the address. The compiled binary contains the address, so keep configured builds private.

## Privacy and ownership

The connection settings explain what PDFPair sends. **Save and Allow** stores the key in this Mac’s Keychain and enables the current service. With remote translation enabled, clicking **Translate**, **Retry** or a Finder translation action sends extracted text and the saved API key to the configured TUM service without a separate confirmation. The service uses unencrypted HTTP. Others could read or change the data. Use a trusted TUM network or VPN and translate only documents you may share.

You can turn off **Allow remote translation** without deleting the key. Removing the key also revokes permission. A change to the server or model requires fresh approval. Saving a key does not test the connection. **Test Connection** asks separately before sending a fixed fictional sentence. The offline example works with remote translation disabled.

PDFPair checks each file and its destination before translation. It verifies the open file before and after reading, rejects replacement links and publishes the output by exclusive rename inside the verified folder. Finder checks the selection before processing and rechecks each input in turn. Cancellation cannot recall data already sent. Verify that every page translated successfully before relying on an export.

The connection test and document translation both send a direct HTTP POST to the fixed chat endpoint. On the trial Mac, URLSession upgraded the lab URL to HTTPS and the TLS handshake failed. PairTransport now uses the macOS system libcurl in process through CHTTP. Each request uses a fresh handle, skips proxies and refuses redirects. The client limits response bodies to 512 KiB and stops after 90 seconds of inactivity or 120 seconds overall. The app requires no App Transport Security exceptions.

PairCore defines sendable contracts. PairPDF owns extraction, geometry, coverage checks and rendering. PairTransport owns requests, mapping and response validation. A separate offline entry point accepts only the built-in example. Cancelling its folder picker or changing selection during the picker aborts that attempt. The app injects a deterministic translator for its synthetic demo only. Its fictional payment notice includes a signed credit, a total and an inclusive deadline. The example uses the same layout and renderer as a selected document. It never substitutes the demo for a user document.

## Development

Use Xcode command line tools with Swift 6. The app uses system frameworks and the macOS SDK’s libcurl. It has no external package dependencies.

```sh
xcrun swift build
xcrun swift test
xcrun swift test -c release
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

## Local packaging

From the repository root, run `Packaging/build.sh "$PWD/dist"` with a fresh destination. The script builds for the current Mac architecture, strips debug information, checks for development paths, generates the icon, signs ad hoc and tests both layouts in each demo language. The DMG and ZIP both include PDFPair.app and both optional translation workflows. The script verifies the disk image, checks the extracted app signature and compares both extracted workflows with their originals. It also writes SHA-256 checksums and the Chinese guide. The local trial targets Apple silicon. The process does not install or notarize the app. Gatekeeper may block an unnotarized copy. Do not weaken system protections.

The diagnostic mode refuses a demo with any rendering warning and writes a PDF only to redirected standard output. It accepts `zh` or `en` and an optional `--translation-only` flag. It accepts no input file or authentication argument. It bypasses GUI registration, Keychain and model construction. Use a fresh directory to protect existing files.

```sh
out=$(mktemp -d)
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf zh > "$out/zh.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en > "$out/en.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en --translation-only > "$out/en-only.pdf"
```
