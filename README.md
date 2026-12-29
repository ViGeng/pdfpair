# PDFPair

**PDFPair is a PDF translation tool for macOS.** Export the translation alone for reading or printing, or keep each original page beside its translation to check a deadline or compare a table.

![PDFPair shows a fictional payment notice with the original on the left and the translation on the right.](docs/images/translated-example.png)

The current build translates selectable German text into English or Simplified Chinese. It requires macOS 14 or later. **The public build includes an offline example.** Translating your own documents requires an [authorized lab build](#configure-an-authorized-lab-build).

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

Under **Layout**, choose how you want to read the PDF before you confirm the export.

- **Side by side** is the default. Each page shows the original on the left and its translation on the right, as in the example above.
- **Translation only** keeps the page order and visible page size, with one translated page per source page. [Preview the English example](docs/images/translation-only.png).

Both layouts keep the source intact. For example, translating `Rechnung.pdf` into English creates `Rechnung - en.pdf` or `Rechnung - en - translation.pdf`. If a name is taken, PDFPair adds a number. Pages without selectable text and blocks that cannot be laid out safely can retain original content. Check the warnings before relying on the result.

## Open a PDF from Finder

1. Install [the packaged app](#local-packaging) in Applications and launch it once.
2. Double-click `Translate PDF.workflow` beside the app in the disk image or extracted ZIP and choose **Install**. You can also copy the workflow to `~/Library/Services/`.
3. Right-click a single local PDF in Finder and choose **Quick Actions › Translate PDF**. If the action is missing, choose **Customize** under **Quick Actions** and enable **Translate PDF**. Some macOS versions place **Customize** under **More**. [Apple’s Finder guide](https://support.apple.com/guide/mac-help/perform-quick-actions-in-the-finder-on-mac-mchl97ff9142/mac) describes these controls.

The Quick Action passes the original file path to PDFPair. The app opens for review and defaults to saving next to the original. You can change the folder, target language and layout before clicking **Translate…**. Check the file, server and destination in the confirmation sheet. Selecting the file sends nothing. If a translation is running, wait for it to finish and open the next file again.

You can also use **Services › Translate PDF with PDFPair** or **Open With › PDFPair** without installing the workflow. Finder uses the system language for these menus. Removing `~/Library/Services/Translate PDF.workflow` removes only the Quick Action.

## What to check in a translation

PDFPair handles one PDF at a time, up to 64 MiB and 300 pages. The engine reads clear two-column layouts by column and tables by row. Images and annotations remain untranslated. Scans need a selectable text layer.

The engine preserves a short name in a bold, indented letterhead above a larger title near the top left of the page. Other layouts may still send names for translation. The client formats a standard German transfer request locally when the entire block matches the amount and deadline pattern, optionally followed by a payment reference using a document or invoice number. It sends instructions with extra conditions to the model for translation in full.

The client preserves recognized standalone postal lines, formal names and short time or power measurements locally. It formats common percentile headings locally and treats German month and year pairs as a single date. The renderer verifies dates with the same formatter. The client checks the direction of explicit refunds near each amount and tests whether common phrases that remove a payment obligation keep their meaning. These rules cannot establish every role or condition. Treat every result as a reading aid and verify names, recipients, payment direction and deadlines against the source.

## Configure an authorized lab build

The repository omits the private server address. The default destination is `http://pdfpair.invalid/v1`, and the transport rejects delivery to that placeholder. For an authorized TUM build, create the ignored file `Sources/CHTTP/LocalEndpoint.h` before compiling. Define `PDFPAIR_BASE_URL` as a quoted HTTP base URL ending in `/v1` for the approved server. The client appends `/chat/completions` and requests `qwen4`. Keep credentials out of the header. Rebuild from a clean build directory after changing the address. The compiled binary contains the address, so keep configured builds private.

## Privacy and ownership

Opening or dropping a PDF only changes the selection. Before showing the confirmation sheet, the app checks the file again. It accepts a change to the status timestamp alone only if the file identity, size, modification time and nonzero write generation still match. If the volume cannot supply a write generation, the full timestamps must match.

Changing the layout or target language invalidates an earlier confirmation. The app also checks the displayed source path, file version and destination against the reviewed selection. The app checks the regular file descriptor before and after reading, refuses replacement links and verifies the path again. A metadata change after review stops the operation before any upload. If the content checks still match, the user can confirm again without picking the file again. The app reads the selected document only after confirmation and caps it at 64 MiB and 300 pages. It publishes a private temporary file with an exclusive rename relative to the verified folder descriptor. Collisions receive numbered suffixes. A failed save requires another run and confirmation. Cancellation cannot recall data already sent, and a completed rename is final.

The app owns the confirmation UI, a non-synchronizing generic password in the local macOS Keychain, and result presentation. Saving or replacing a key does not test the connection. Testing requires separate consent and translates one fixed synthetic sentence with masked date and amount. It uses the selected target language and sends no filename or document content. The app displays its single compiled destination before sending. HTTP exposes credentials and text to interception or tampering. Use only a trusted TUM network or VPN with authorization for the document. No assumption is made about service availability, retention or accuracy.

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
plutil -lint "Packaging/Translate PDF.workflow/Contents/"{Info.plist,document.wflow}
bash -n Packaging/build.sh
```

Tests use synthetic data, injected memory stores and test doubles. Transport tests also bind a temporary listener to IPv4 loopback to exercise real HTTP requests without contacting the lab. The end-to-end app tests replace only HTTP delivery, check both output languages, cancel during a request and run the connection test with the selected file removed. The snapshot test renders both interface languages in light and dark appearances under `.build/app-snapshots`. The Quick Action tests substitute a recording command for the app launcher. They check the original path and reject invalid selections without activating Finder. Test Finder activation, keyboard navigation and VoiceOver manually on an authorized Mac. An ad hoc build may require renewed permission for the local Keychain after an update.

The [changelog](CHANGELOG.md) records the manual Finder check for the build 5 workflow. The earlier build 4 trial used the installed app and the TUM service with eight synthetic German PDFs in both languages. Twelve translations passed on the first attempt. The English appointment and Chinese refund letter each needed one retry. Both attempts on the image-only document stopped as expected. None of the 16 initial opens produced a false file-change alert. The local comparison report and test PDFs are excluded from the repository.

## Local packaging

From the repository root, run `Packaging/build.sh "$PWD/dist"` with a fresh destination. The script builds for the current Mac architecture, strips debug information, checks for development paths, generates the icon, signs ad hoc and tests both layouts in each demo language. The DMG and ZIP both include PDFPair.app and the optional Translate PDF workflow. The script verifies the disk image, checks the extracted app signature and compares the extracted workflow with the original. It also writes SHA-256 checksums and the Chinese guide. The local trial targets Apple silicon. The process does not install or notarize the app. Gatekeeper may block an unnotarized copy. Do not weaken system protections.

The diagnostic mode refuses a demo with any rendering warning and writes a PDF only to redirected standard output. It accepts `zh` or `en` and an optional `--translation-only` flag. It accepts no input file or authentication argument. It bypasses GUI registration, Keychain and model construction. Use a fresh directory to protect existing files.

```sh
out=$(mktemp -d)
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf zh > "$out/zh.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en > "$out/en.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en --translation-only > "$out/en-only.pdf"
```
