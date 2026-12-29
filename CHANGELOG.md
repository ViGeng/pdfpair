# Changelog

## Package baseline | 2026-12-26 01:25 UTC

The first step establishes independent module boundaries for parallel work. The package now defines contracts and empty targets without external dependencies.

## Native app and packaging | 2026-12-26 01:32 UTC

The app slice adds Finder intake, explicit consent, local Keychain controls, exclusive output creation and a synthetic example. Nine tests passed with doubles. A disposable ZIP and disk image passed verification. Release packaging stops at the offline demo until integration.

## Release debug information | 2026-12-26 01:33 UTC

The release build omits debug information instead of mapping SDK module paths. The stripped binary passed the path scan and ad hoc signature check without the earlier debug symbol warnings.

## Module integration | 2026-12-26 01:38 UTC

The application now uses DocumentEngine and TUMClient with written-date handling. The input limit matches the engine. Integrated behavior still needs offline verification.

## Consent and connection test | 2026-12-26 01:43 UTC

The shared date parser moved to PairCore. The consent sheet now shows the path and binds the selection revision, file metadata, target and destination. An explicit one-sentence translation probe uses the normal masked request and parser. The Chinese date fallback still needs a separate engine fix.

## Trial checks and guide | 2026-12-26 01:46 UTC

Offscreen captures now cover confirmation, connection checks, first use, oversized input and the actual demo. The guide covers installation and trust limits. The release script includes the guide and refuses a demo with rendering warnings.

## Transport review | 2026-12-26 01:47 UTC

The invoice-label and payment-direction checks are integrated. All 29 transport tests passed. Two additional app tests verified cancellation during delivery and proved the connection check works with the selected file removed in both languages.

## Offline picker consent | 2026-12-26 01:48 UTC

The offline entry point only accepts the example. Folder selection now rejects cancellation and any revision change during the modal picker. Tests cover both picker outcomes with intervening Finder opens and reselections.

## Integrated trial 1.0.0 | 2026-12-26 01:49 UTC

The engine now checks localized dates and improves placement of signed amounts and table headers. All 59 Swift tests passed, including both offline demos and 16 full conversion cases with a substituted HTTP sender. Live connectivity and real Keychain access remain unverified.

## Fictional payment notice | 2026-12-26 01:51 UTC

The offline sample now pairs a styled one-page German letter with its translation. Tests verify selectable fictional labels, unchanged credits and amounts, aligned rows, the deadline, a reminder and page numbers. All 59 Swift tests passed with both languages.

## Final offline acceptance | 2026-12-26 01:56 UTC

The trial includes two-column reading order and payment checks scoped to each amount. Both debug and release configurations passed all 63 tests, including 31 transport, 15 PDF engine and 17 app tests. The Chinese guide describes local installation and cleartext consent. Live use remains unverified.

## Page number readability | 2026-12-26 02:08 UTC

The private trial remains at 1.0.0. The renderer now checks the space around isolated right-aligned page numbers before restoring their original type size. A regression test covers clear and obstructed footers.

## Lab HTTP connection | 2026-12-29 13:13 UTC

The plan was to keep the existing llama.cpp HTTP endpoint and prevent the automatic HTTPS upgrade observed on the trial Mac. Version 1.0.0 build 2 uses system libcurl for the fixed TUM destination and retains the confirmation sheets. It refuses redirects and skips proxies. The old ATS exception was removed.

All 69 tests passed in Debug and Release. Debug used a separate SwiftPM native build directory after the SDK cache stalled. The native Release test runner opened the app instead of executing tests. The default Release runner passed in a fresh scratch directory. The signed local app produced both offline demos, and its settings sheet displayed the expected endpoint after installation. An empty request from the transport returned HTTP 401 without a credential. Authenticated inference remains unverified.

## File review and translation safeguards | 2026-12-29 14:01 UTC

The plan was to reproduce Finder metadata changes, keep the full refund letter translatable and reject reversed payments. Version 1.0.0 build 3 checks the file write generation before presenting consent and still rejects changes during confirmation. It recognizes standalone addresses, formal names and short measurements. It also protects month and year pairs, renders common percentile headings locally and checks refund direction and negative payment obligations.

All 81 tests passed in both Debug and Release. The installed binary matched the signed local build, and the two packaged examples rendered successfully. Offline replay used the eight original synthetic PDFs and reconstructed translations from the previous trial. It produced 14 files with 22 paired pages. Both pure scans stopped as expected. The live run reached a macOS Keychain prompt before the desktop locked, so the new model instructions and full Finder workflow still need an authenticated retest. The local comparison report is in `output/pdf/PDFPair-QA-build3/index.html`.

## Live translation and letterhead preservation | 2026-12-29 14:35 UTC

The plan was to repeat the eight-document trial through the installed app after authorization and check the results against the originals. Build 3 passed the file review checks, but the Chinese appointment failed validation three times. Both languages translated the invoice issuer as a common noun. A separate payment instruction also failed validation in isolation.

Version 1.0.0 build 4 preserves short letterheads above larger titles and accepts unchanged short names containing common German connectors. The client formats an exact transfer request with an optional payment reference locally. Regression tests cover the letterhead layout and ensure that conditions and exceptions remain in the translation path.

All 85 tests passed in both Debug and Release. The installed app saved 12 translations on the first attempt through TUM. The Chinese refund letter and the English appointment each passed after one retry. Both image-only tests stopped as expected. All 16 first opens changed the file status timestamp without triggering a false alert. A metadata edit while the confirmation sheet was open stopped the operation, and retrying kept the same selection.

The 14 exports contain 22 paired pages. PDFKit and Poppler rendered every page, and Ghostscript passed strict checks. The pypdf reader reported zero offsets for some cross-reference entries. A playback order sentence remains ambiguous, and one Chinese heading varies across pages. The local evidence and comparisons are in `output/pdf/PDFPair-QA-build4/index.html`.

## Public source for build 4 | 2026-12-29 14:44 UTC

The plan was to publish the tested application source while keeping the lab address and local evaluation files private. The public build rejects requests to its placeholder destination. An authorized build can include a single address from a local header that Git ignores.

The clean public source passed 86 tests in both Debug and Release. The Release executable produced both offline demos. The configured local build passed the Debug suite and retained the destination used by the installed app. The public repository excludes the private development history and local test outputs.

## Finder Quick Action and bilingual interface | 2026-12-29 15:23 UTC

The plan was to open a single original PDF from Finder’s Quick Actions menu, add English and Simplified Chinese controls, and show what PDFPair produces. Version 1.0.0 build 5 packages an optional Automator workflow beside the app. The interface defaults to English and remembers its language independently of the translation target. The README now includes native screenshots and a rendered offline example. Issue [#4](https://github.com/ViGeng/pdfpair/issues/4) tracks the proposed translation-only export. The current renderer still exports side-by-side pages.

On macOS 26.7.3, the tester copied `Translate PDF.workflow` to `~/Library/Services`, refreshed Services and confirmed that **Translate PDF** was enabled under **Quick Actions › Customize**. It appeared directly under **Quick Actions** in Finder’s right-click menu. The installed build 4 received `Invoice 账单 1.pdf` in its existing process and `Notice 测试 2.pdf` after a cold launch. Both selections showed the original directory. Neither created a file. The check stopped before translation and left the installed app unchanged.

An isolated public build passed all 93 tests in both Debug and Release. The tests cover the workflow’s arguments, failed launches, Services and Open With delivery, busy feedback and consent. The native views rendered in both interface languages and appearances. The build 5 disk image, ZIP round trip, app signature and both offline exports passed verification. A clean installation of build 5 and authenticated translation were outside this check.

## Optional translation-only export | 2026-12-29 15:55 UTC

The plan for [#4](https://github.com/ViGeng/pdfpair/issues/4) was to let readers print or view a translation at the original page size. Version 1.0.0 build 6 keeps side-by-side output as the default. The new layout omits the extra original page and keeps the existing translation placement, fallback content and warnings. Both the offline example and the document review use the selected layout. Changing it invalidates a prior confirmation. Translation-only filenames add ` - translation` before any collision number.

The isolated public build passed all 96 tests in Debug and Release. The tests cover rotated and cropped pages, page order, fallback warnings, stale confirmation and file collisions. The signed app exported both layouts in English and Simplified Chinese. At 72 dpi, each 595 × 842 point example matched the translated half of its 1190 × 842 point counterpart pixel for pixel. Text extraction found the German heading only in the paired examples. The DMG and ZIP passed verification. The tests used synthetic input and did not contact the lab service.

## English input for Simplified Chinese | 2026-12-29 19:17 UTC

The plan was to reproduce a validation failure when translating the English example back into Chinese and preserve the existing checks on numeric fields. Build 6 treated the day and year in `15 May 2030` as separate numbers. An offline replay rejected a reply that put the year first. The original service response was unavailable, so the exact cause of the reported failure remains unconfirmed.

Build 7 keeps English dates together through translation and rendering. The Chinese translation prompt and file picker hint now cover German and English input. The client also checks common English payment instructions, inclusive deadlines and negation. An isolated build passed all 102 tests in Debug and Release. A simulated response produced a one-page Chinese PDF from the build 6 English example. The signed local preview opened the same source with **Translation only** selected. The checks did not contact the lab service.

## Chinese input for English and validation messages | 2026-12-29 19:42 UTC

The plan was to translate the Chinese example back into English and identify the cause of future validation failures without exposing document text. In an offline replay, build 7 masked the year, month and day separately and rejected an English reply that put the day first. PDFKit also combined two widely separated table headings. The original service response was unavailable.

Build 8 keeps recognized Chinese dates together and separates table cells when the glyph positions show a wide gap. The English prompt now covers German and Chinese. The client checks common Chinese transfer requests, inclusive payment deadlines and negations. Validation messages distinguish reply format and block mapping failures from failed checks on individual blocks. The latter identify the page, block and type of check.

The isolated Debug and Release builds each passed 112 tests. A separate replay of the exact fictional Chinese PDF with simulated replies produced both English layouts. The amounts and dates matched the source, and the two column headings remained separate. The signed local preview opened that PDF with **English** and **Translation only** selected. The checks stopped before sending a request to the lab service.

## Installed build 8 and live translation check | 2026-12-29 21:00 UTC

The plan was to identify the failing application and repeat the same English-to-Chinese translation with the installed build. The window showed the English example from the build 8 folder, but the running executable was the installed build 6. The earlier preview launches had left that installation unchanged. The exact validation failure in the older service response remains unknown.

The signed build 8 replaced build 6 in Applications. Its executable matched the tested candidate, and Launch Services preferred the installed bundle for the Quick Action. One authorized translation through the app and TUM service produced an A4 page on the first attempt. Text extraction and visual inspection confirmed the table columns, signed credit and total. The inclusive payment deadline and both negative instructions retained their meaning. The source file hash stayed unchanged. No online retries were needed.

## Connection permission and background Finder translation | 2026-12-29 21:23 UTC

The plan was to move permission for remote translation into connection settings and let Finder translate one or more PDFs without opening a window. Build 9 remembers permission for the current server and model. Users can revoke it without deleting the saved key. The app and both Finder actions use the last layout selected in the app. The initial layout is **Translation only**.

The two new workflows replace the old **Translate PDF** Quick Action. They call the installed executable directly and save a separate file beside each source. A batch keeps successful outputs if a later document fails. The isolated Debug and Release builds each passed 120 tests. The DMG and ZIP passed verification. In an offline Automator test, each workflow processed two fictional PDFs and saved two translations.

The installed build 9 executable matched the tested candidate. Both installed workflows matched their packaged sources. With permission enabled for the existing connection, Finder translated an English notice into Simplified Chinese while the app was open. macOS requested Keychain access on that first run. After the app quit, Finder translated a Chinese notice into English. Neither action brought up a PDFPair window. Both live translations succeeded on the first attempt. Each output was a single A4 page with the expected amounts and payment deadline. Both source hashes stayed unchanged.

## Public release 1.0.0 (build 9) | 2026-12-29 21:30 UTC

The plan was to publish the tested build for Apple silicon and keep the configured lab installation separate. The public download instructions now explain the offline example before setup. A clean Git export excluded the private server configuration. The mounted DMG and extracted ZIP contained identical signed app bundles and both Finder workflows. The executable contained the public placeholder. The release checksum file covers both archives and the Chinese guide.

## Configurable connections and Homebrew updates | 2026-12-29 21:45 UTC

The plan was to make 1.1.0 (build 10) configurable without recompiling and preserve the connection across Homebrew upgrades. The app and Finder share the saved base URL, model and permission. The API key remains in the local Keychain. A new base URL requires a new key. A migrated build 9 connection can use the original Keychain record and request options.

Both Debug and Release passed 130 tests with fictional inputs. The tests cover unconfigured launches, connection changes, permission revocation, preference reloads, a Finder export after relaunch and an HTTP loopback request. The release workflow checks pull requests and main, then publishes verified archives on matching version tags. The Homebrew tap has a separate scheduled update workflow.

## Release test startup on macOS CI | 2026-12-29 21:54 UTC

The first hosted run passed 130 Debug tests. Swift 6.3.3 linked the optimized test bundle but produced no test results before cancellation. The release step now runs Swift Testing with Swift Build in its own scratch directory. It enforces a timeout and checks for a successful nonempty test run. The explicit local runner passed all 130 tests.

## Apple silicon packaging check | 2026-12-29 22:00 UTC

Both test configurations passed all 130 tests on GitHub. The runner verified the DMG and ZIP, but its Xcode 26.6 lipo command interpreted the file name as another architecture. The workflow now puts the executable before the architecture list. A local check accepted arm64 and rejected x86_64 on the same release binary.
