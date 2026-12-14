# Scanner engine setting (fork only)

Status: approved approach; short design for a small change. Fork-only, not meant for upstream.

## Intent

Upstream (#610) replaced the camera scanner with its own OpenCV-based one. The fork owner finds
`cunning_document_scanner` (Google ML Kit on Android, VisionKit on iOS) more polished and wants a
setting that chooses which scanner opens. OpenCV stays available as the alternative.

## Goals

- A setting that chooses between **cunning** and **OpenCV** for camera scanning.
- Both "new scan" and "add pages to an existing draft" respect the setting.
- Pages from cunning become normal draft pages, so drafts, previews, reordering, the page editor
  and upload work unchanged.

## Non-goals

- Sending this upstream, or a separate build without Google code for F-Droid.
- Changing upstream's OpenCV scanner or its page editor.
- Cunning's PDF output or gallery import (camera only).

## Anti-goals

- Breaking existing drafts or the OpenCV path.
- Large edits to upstream files that would make future upstream merges painful.

## Approaches

1. **Cunning feeds upstream's draft model (chosen).** Each cunning image is stored as a draft page
   with a full-image crop. Only the step that opens the camera branches on the setting.
2. Run cunning, then open upstream's scanner to review the pages. Rejected: two scanning screens,
   which defeats the reason for wanting cunning.
3. Restore the fork's old flow that skipped drafts. Rejected: upstream removed the method that flow
   used to add scans (`addScan`), so it would need a second storage path that conflicts on every
   merge.

## Design

- **Dependency:** `cunning_document_scanner: ^3.1.0`. Its `scanDocuments` returns typed results.
  It has its own basic scanner for devices without Google Play services (e.g. Huawei), so the app
  needs no fallback to OpenCV. Platform minimums are met: Android minSdk 24, iOS 13.
  *Name clash:* cunning exports its own `ScanResult`, so import it with a prefix.
- **Setting:** enum `ScannerEngine { cunning, opencv }` in
  `lib/features/settings/model/scanner_engine.dart`. It is stored on `GlobalSettings` as
  `scannerEngine`, defaulting to `cunning`. Settings saved before this change, which lack the key,
  must load as `cunning` (*my call:* the owner prefers it).
- **Settings UI:** a `ScannerEngineSetting` tile in the "Behavior" section of `settings_page.dart`.
  It uses the existing `RadioSettingsDialog` pattern (see `DefaultDownloadFileTypeSetting`).
  English strings in the template ARB only; other locales fall back to English (*my call*).
- **Import step:** a fork-owned file, `lib/features/document_scan/services/cunning_scan_import.dart`:
  - It calls `CunningDocumentScanner.scanDocuments(output: images, scannerSource: camera,
    androidScannerMode: full)` with page limit 100 (*my call*: the plugin's default).
  - It copies each returned image into the draft's `original/` and `edited/` directories under
    fresh unique names, then calls `cleanCache()`.
  - It builds an upstream `ScanResult` per image: the original image size, a crop frame covering
    the whole image, `quarterTurns` 0, `ScanColorFilter.none`, the default `bwThreshold`, and
    `enhanced` false.
  - The pure "files + sizes → ScanResults" part sits in its own function so it can be unit-tested.
- **Hook in `scanner_page.dart`:** an early `if` at the top of `_openDocumentScanner` and
  `_openExistingDocumentScanner` calls the fork-owned file when the setting is cunning.
  - New scan: `createDocumentScan(persist: false)`, then import. With pages, call
    `persistDocumentScan`; on cancel or no pages, call `discardDocumentScanDraft`.
  - Existing draft: import, then `refreshDocumentScanFromScanner(id, [...existing, ...new])`.
  - Errors: a cancel returns null, so do nothing. Any `CunningDocumentScannerException`, including
    `permission_denied`, goes to `showGenericError`. Never leave an empty draft behind.
- **Docs:** update CLAUDE.md's "Document scanning" note to describe the setting.

## Tests

- Unit: the ScanResult builder (full-image crop, defaults, file names) and the `GlobalSettings`
  JSON round-trip, including old JSON without the key, which must give `cunning`.
- Manual: on the Pixel 7, scan with cunning (new scan and add to draft), switch to OpenCV and scan
  again, edit a cunning page in upstream's editor, then upload.

## Left to the builder

- Confirm `DocumentFrame`'s coordinate space; it appears to be original-image pixels.
- Choose how to read image dimensions cheaply without fully decoding large JPEGs.
- Exact label wording.
