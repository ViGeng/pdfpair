# PDFPair

PDFPair is a macOS 14+ utility for reading German PDFs alongside Simplified Chinese or English translations. The interface and [quick guide](Guide.zh-Hans.md) are in Simplified Chinese.

Version 1.0.0 (build 4) distinguishes Finder metadata updates from changes to the selected document on volumes that report a file write generation. The app translates PDFs with extractable text. It leaves images and annotations untranslated. The engine groups clear two-column layouts by column and keeps tables in row order.

The engine preserves a short name in a bold, indented letterhead above a larger title near the top left of the page. Other layouts may still send names for translation. The client formats a standard German transfer request locally when the entire block matches the amount and deadline pattern, optionally followed by a payment reference using a document or invoice number. It sends instructions with extra conditions to the model for translation in full.

The client preserves recognized standalone postal lines, formal names and short time or power measurements locally. It formats common percentile headings locally and treats German month and year pairs as a single date. The renderer verifies dates with the same formatter. The client checks the direction of explicit refunds near each amount and tests whether common phrases that remove a payment obligation keep their meaning. These rules cannot establish every role or condition. Treat every result as a reading aid and verify names, recipients, payment direction and deadlines against the source.

## Try PDFPair

The public source builds with the offline demo enabled. The demo renders a fictional payment notice in either target language. It needs no account or network access. Run the following commands on a Mac with Swift 6 and the macOS SDK.

```sh
xcrun swift build
xcrun swift run PDFPair
```

Choose **离线示例 · 无需密钥**, select a language and click **生成离线示例**. To use Finder Services, install a packaged copy and launch it once. In Finder, right-click one PDF, open **Services** and choose **用 PDFPair 翻译 PDF**. The app opens the selected file for review.

## Configure an authorized lab build

The repository omits the private server address. The default destination is `http://pdfpair.invalid/v1`, and the transport rejects delivery to that placeholder. For an authorized TUM build, create the ignored file `Sources/CHTTP/LocalEndpoint.h` before compiling. Define `PDFPAIR_BASE_URL` as a quoted HTTP base URL ending in `/v1` for the approved server. The client appends `/chat/completions` and requests `qwen4`. Keep credentials out of the header. Rebuild from a clean build directory after changing the address. The compiled binary contains the address, so keep configured builds private.

## Privacy and ownership

The app handles a single PDF at a time. Finder Services, Open With, drag and drop, and the file picker only change the selection. Before showing the confirmation sheet, the app checks the file again. It accepts a change to the status timestamp alone only if the file identity, size, modification time and nonzero write generation still match. If the volume cannot supply a write generation, the full timestamps must match.

Confirmation binds to the displayed source path, selection revision, file version, language and destination. The app checks the regular file descriptor before and after reading, refuses replacement links and verifies the path again. A metadata change after review stops the operation before any upload. If the content checks still match, the user can confirm again without picking the file again. The app reads the selected document only after confirmation and caps it at 64 MiB and 300 pages. It publishes a private temporary file with an exclusive rename relative to the verified folder descriptor. Collisions receive numbered suffixes. A failed save requires another run and confirmation. Cancellation cannot recall data already sent, and a completed rename is final.

The app owns the confirmation UI, a non-synchronizing generic password in the local macOS Keychain, and result presentation. Saving or replacing a key does not test the connection. Testing requires separate consent and translates one fixed synthetic sentence with masked date and amount. It uses the selected target language and sends no filename or document content. The app displays its single compiled destination before sending. HTTP exposes credentials and text to interception or tampering. Use only a trusted TUM network or VPN with authorization for the document. No assumption is made about service availability, retention or accuracy.

The connection test and document translation both send a direct HTTP POST to the fixed chat endpoint. On the trial Mac, URLSession upgraded the lab URL to HTTPS and the TLS handshake failed. PairTransport now uses the macOS system libcurl in process through CHTTP. Each request uses a fresh handle, skips proxies and refuses redirects. The client limits response bodies to 512 KiB and stops after 90 seconds of inactivity or 120 seconds overall. The app requires no App Transport Security exceptions.

PairCore defines sendable contracts. PairPDF owns extraction, geometry, coverage checks and rendering. PairTransport owns requests, mapping and response validation. A separate offline entry point accepts only the built-in example. Cancelling its folder picker or changing selection during the picker aborts that attempt. The app injects a deterministic translator for its synthetic demo only. Its fictional payment notice includes a signed credit, a total and an inclusive deadline. The example uses the same spread renderer as a selected document. It never substitutes the demo for a user document.

## Development

Use Xcode command line tools with Swift 6. The app uses system frameworks and the macOS SDK’s libcurl. It has no external package dependencies.

```sh
xcrun swift build
xcrun swift test
xcrun swift test -c release
xcrun swift-format lint --strict --recursive Sources/PDFPairApp Tests/PDFPairAppTests Packaging/Icon.swift
plutil -lint Packaging/Info.plist
bash -n Packaging/build.sh
```

Tests use synthetic data, injected memory stores and test doubles. Transport tests also bind a temporary listener to IPv4 loopback to exercise real HTTP requests without contacting the lab. The end-to-end app tests replace only HTTP delivery, check both output languages, cancel during a request and run the connection test with the selected file removed. The app snapshot test renders invisible native views under `.build/app-snapshots`. These are UI fixtures, not proof of Finder registration or server connectivity. Test Finder activation, keyboard navigation and VoiceOver manually on an authorized Mac. An ad hoc build may require renewed permission for the local Keychain after an update.

The local build 4 trial used the installed app and the TUM service with eight synthetic German PDFs in both languages. Twelve translations passed on the first attempt. The English appointment and Chinese refund letter each needed one retry. Both attempts on the image-only document stopped as expected. None of the 16 initial opens produced a false file-change alert. The local comparison report and test PDFs are excluded from the repository.

## Local packaging

From the repository root, run `Packaging/build.sh "$PWD/dist"` with a fresh destination. The script builds for the current Mac architecture, strips debug information, checks for development paths, generates the icon, signs ad hoc and tests both demo languages. It verifies the disk image and the signature of a ZIP round trip. It emits the local app, a drag-to-Applications DMG, a ZIP, SHA-256 checksums and the Chinese guide. The local trial targets Apple silicon. The process does not install or notarize the app. Gatekeeper may block an unnotarized copy. Do not weaken system protections.

The diagnostic mode refuses a demo with any rendering warning and writes a PDF only to redirected standard output. It accepts exactly `zh` or `en`, with no input file or authentication argument. It bypasses GUI registration, Keychain and model construction. Use a fresh directory to protect existing files.

```sh
out=$(mktemp -d)
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf zh > "$out/zh.pdf"
dist/PDFPair.app/Contents/MacOS/PDFPair --demo-pdf en > "$out/en.pdf"
```
