# Scanner Engine Setting Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user choose in Settings whether the camera scan uses `cunning_document_scanner` (ML Kit / VisionKit) or upstream's OpenCV scanner, with cunning pages landing in upstream's draft model.

**Architecture:** A persisted `ScannerEngine` value on `GlobalSettings`, a radio settings tile, and one fork-owned import file that runs cunning and turns its images into upstream `ScanResult` draft pages. `scanner_page.dart` gets only an early `if` in its two camera-opening methods.

**Tech Stack:** Flutter 3.41.0 (pinned submodule), HydratedCubit `LocalStore`, json_serializable/copy_with, `cunning_document_scanner` 3.1.0.

**Spec:** `docs/superpowers/specs/2026-12-14-scanner-engine-setting-design.md`

## Global Constraints

- Fork only; keep edits to upstream files minimal (anti-goal: painful upstream merges).
- Default engine is `cunning`, including stored settings that predate the key.
- Cunning: `scanDocuments(noOfPages: 100, scannerSource: ScannerSource.camera, output: ScanOutput.images, androidScannerMode: AndroidScannerMode.full)`; dependency `cunning_document_scanner: ^3.1.0`. Import it with a prefix (`as cunning`) because it exports its own `ScanResult`.
- New strings go in `lib/l10n/intl_en.arb` only; run `flutter gen-l10n` after editing.
- Generated files (`*.g.dart`, `lib/generated/l10n`) are not tracked; never `git add` them.
- **Toolchain on this Mac:** use `./flutter/bin/flutter` and `./flutter/bin/dart` (Flutter 3.41.0). Prefix every command with `PATH="$HOME/Library/Android/sdk/cmake/4.1.2/bin:$PATH"`. Host builds (`build_runner`, `flutter test`) need a temporary block at the end of `pubspec.yaml`, added in Task 0 and never committed:
  ```yaml
  # TEMP (local verification only, do not commit)
  hooks:
    user_defines:
      dartcv4:
        macos:
          generator: Ninja
  ```
  To stage `pubspec.yaml` without that block, run
  `git update-index --cacheinfo 100644,$(sed '/^# TEMP (local verification only/,$d' pubspec.yaml | git hash-object -w --stdin),pubspec.yaml`.
- Codegen: `./flutter/bin/dart run build_runner build --delete-conflicting-outputs` (about 6 minutes the first time).

## Review Focus

1. **The user cancels cunning on a brand-new scan:** no empty draft may remain. Tested in Task 3 (`returns null when the scanner is cancelled`) and wired in Task 4 (discard).
2. **Cunning returns zero images, not null:** treat it as a cancel. Tested in Task 3 (`returns empty list when scanner returns no images`).
3. **Settings JSON from before this change, or with an unknown engine name:** must load as `cunning`. Tested in Task 1.
4. **Two scans add pages to the same draft:** file names must never collide with existing pages. Tested in Task 3 (`gives every page a unique file name`).
5. **Camera permission denied or a scanner error:** show the generic error; for a new scan, discard the draft. Wired in Task 4 and checked manually in Task 5.

---

### Task 0: Local toolchain setup

- [ ] **Step 0:** Commit the spec and this plan: `git add docs/superpowers && git commit -m "docs: scanner engine setting design and plan"`.
- [ ] **Step 1:** Append the TEMP Ninja block (Global Constraints) to `pubspec.yaml`. Don't commit it.
- [ ] **Step 2:** Run `./flutter/bin/flutter pub get`, then the codegen command. Expected: `Built with build_runner ... wrote N outputs`.
- [ ] **Step 3:** Run `./flutter/bin/flutter test test/src/widget_test.dart`. Expected: PASS. This is the baseline; upstream's 2 known failures in `document_cubit_test.dart` and `reachability_probe_test.dart` are not ours.

### Task 1: `ScannerEngine` setting model

**Files:**
- Create: `lib/features/settings/model/scanner_engine.dart`
- Modify: `lib/core/store/slices/global_settings.dart`
- Test: `test/src/features/settings/scanner_engine_settings_test.dart`

**Interfaces:**
- Produces: `enum ScannerEngine { cunning, opencv }`; `GlobalSettings.scannerEngine` (JSON key `scanner_engine`); `copyWith(scannerEngine: ...)`.

- [ ] **Step 1: Write the failing tests**

```dart
test('defaults to cunning', () {
  expect(const GlobalSettings(preferredLocaleSubtag: 'en').scannerEngine, ScannerEngine.cunning);
});
test('round-trips opencv through JSON', () {
  final s = const GlobalSettings(preferredLocaleSubtag: 'en').copyWith(scannerEngine: ScannerEngine.opencv);
  expect(GlobalSettings.fromJson(s.toJson()).scannerEngine, ScannerEngine.opencv);
});
test('loads cunning when the key is missing (settings from before this change)', () {
  final json = const GlobalSettings(preferredLocaleSubtag: 'en').toJson()..remove('scanner_engine');
  expect(GlobalSettings.fromJson(json).scannerEngine, ScannerEngine.cunning);
});
test('loads cunning for an unknown engine name', () {
  final json = const GlobalSettings(preferredLocaleSubtag: 'en').toJson()..['scanner_engine'] = 'bogus';
  expect(GlobalSettings.fromJson(json).scannerEngine, ScannerEngine.cunning);
});
```

- [ ] **Step 2:** Run `./flutter/bin/flutter test test/src/features/settings/scanner_engine_settings_test.dart`. Expected: FAIL (compile error: `ScannerEngine` undefined).
- [ ] **Step 3:** Create the enum. Add `this.scannerEngine = ScannerEngine.cunning` to the constructor, and a field `@JsonKey(unknownEnumValue: ScannerEngine.cunning) final ScannerEngine scannerEngine;`. Rerun codegen.
- [ ] **Step 4:** Run the test again. Expected: 4 PASS.
- [ ] **Step 5: Commit**

```bash
git add lib/features/settings/model/scanner_engine.dart lib/core/store/slices/global_settings.dart test/src/features/settings/scanner_engine_settings_test.dart
git commit -m "feat: add scanner engine setting model"
```

### Task 2: Settings tile

**Files:**
- Create: `lib/features/settings/view/widgets/scanner_engine_setting.dart`
- Modify: `lib/features/settings/view/settings_page.dart` (Behavior section, after `SkipDocumentPreprationOnShareSetting()`)
- Modify: `lib/l10n/intl_en.arb`

**Interfaces:**
- Consumes: `ScannerEngine`, `GlobalSettings.scannerEngine` (Task 1).
- Produces: `class ScannerEngineSetting extends StatelessWidget` (const constructor).

- [ ] **Step 1:** Add ARB keys, each with an `@key` description entry like its neighbours: `"documentScanner": "Document scanner"`, `"scannerEngineCunning": "System scanner (ML Kit / VisionKit)"`, `"scannerEngineOpenCv": "Built-in scanner (OpenCV)"`. Run `./flutter/bin/flutter gen-l10n`. Expected: no errors (untranslated warnings are fine).
- [ ] **Step 2:** Implement `ScannerEngineSetting` as a copy of `DefaultDownloadFileTypeSetting`'s pattern: `GlobalSettingsBuilder` → `ListTile` (title `documentScanner`, subtitle the current engine's label) → `RadioSettingsDialog<ScannerEngine>` with two options → `localStore.updateGlobalSettings((s) => s.copyWith(scannerEngine: v))`.
- [ ] **Step 3:** Add `const ScannerEngineSetting()` to `settings_page.dart`.
- [ ] **Step 4:** Run `./flutter/bin/dart analyze lib/features/settings`. Expected: no new issues.
- [ ] **Step 5: Commit**

```bash
git add lib/features/settings/view/widgets/scanner_engine_setting.dart lib/features/settings/view/settings_page.dart lib/l10n/intl_en.arb
git commit -m "feat: add document scanner selector to settings"
```

### Task 3: Cunning import into draft pages

**Files:**
- Modify: `pubspec.yaml`, `pubspec.lock` (dependency `cunning_document_scanner: ^3.1.0`, next to `pdf:`)
- Create: `lib/features/document_scan/services/cunning_scan_import.dart`
- Test: `test/src/features/document_scan/cunning_scan_import_test.dart`

**Interfaces:**
- Consumes: upstream `ScanResult`, `DocumentFrame`, `ScanColorFilter` (`lib/features/scanner/models/`), `DocumentScan` (`originalDirectory`, `editedDirectory`).
- Produces:
  - `typedef CunningScanFn = Future<List<String>?> Function();`
  - `Future<List<String>?> scanWithCunning()`: calls cunning with the Global Constraints arguments and returns `result?.images`.
  - `ScanResult buildImportedPage({required String fileName, required Size imageSize})`
  - `Future<List<ScanResult>?> importCunningScan(DocumentScan documentScan, {CunningScanFn scan = scanWithCunning, Future<void> Function() cleanCache = cunning.CunningDocumentScanner.cleanCache})`

- [ ] **Step 1: Write the failing tests.** Create a temp dir per test. Make source images with `package:image` (`encodeJpg(Image(width: 40, height: 30))`) written to the temp dir. Build a `DocumentScan` whose `directoryPath` is the temp dir, with `original/` and `edited/` created. Call `TestWidgetsFlutterBinding.ensureInitialized()`.

```dart
test('buildImportedPage uses a full-image crop and neutral edits', () {
  final page = buildImportedPage(fileName: 'a.jpg', imageSize: const Size(40, 30));
  expect(page.originalFileName, 'a.jpg');
  expect(page.editedFileName, 'a.jpg');
  expect(page.originalImageSize, const Size(40, 30));
  expect(page.cropFrame.topLeft, Offset.zero);
  expect(page.cropFrame.topRight, const Offset(40, 0));
  expect(page.cropFrame.bottomRight, const Offset(40, 30));
  expect(page.cropFrame.bottomLeft, const Offset(0, 30));
  expect(page.quarterTurns, 0);
  expect(page.colorFilter, ScanColorFilter.none);
  expect(page.bwThreshold, 10);
  expect(page.enhanced, isFalse);
});
test('returns null when the scanner is cancelled', ...);          // scan: () async => null → null; no files written
test('returns empty list when scanner returns no images', ...);   // scan: () async => [] → isEmpty
test('copies each image into original/ and edited/ with its size', ...); // 2 sources → 2 pages; both files exist in both dirs; originalImageSize == Size(40, 30)
test('gives every page a unique file name', ...);                 // import twice into the same draft → 4 distinct editedFileNames
test('cleans the plugin cache after copying', ...);               // cleanCache called once, after the files exist
```

- [ ] **Step 2:** Run `./flutter/bin/flutter test test/src/features/document_scan/cunning_scan_import_test.dart`. Expected: FAIL (compile error).
- [ ] **Step 3:** Add the dependency. Run `./flutter/bin/flutter pub get`. Implement the file:
  - Name each page `cunning_<uuid v4><source extension>` and copy the source into both directories.
  - Read the size with `ui.ImmutableBuffer.fromFilePath` + `ui.ImageDescriptor.encoded` (no pixel decode), then dispose both.
  - Return `[]` for an empty list and `null` for null.
- [ ] **Step 4:** Run the test again. Expected: 6 PASS.
- [ ] **Step 5: Commit.** Stage `pubspec.yaml` with the `update-index` command from Global Constraints, then:

```bash
git add pubspec.lock lib/features/document_scan/services/cunning_scan_import.dart test/src/features/document_scan/cunning_scan_import_test.dart
git diff --cached pubspec.yaml   # must show only the cunning line, no TEMP block
git commit -m "feat: import cunning scans as draft pages"
```

### Task 4: Hook the setting into the scanner page

**Files:**
- Modify: `lib/features/document_scan/view/scanner_page.dart` (only the tops of `_openDocumentScanner` and `_openExistingDocumentScanner`, plus imports)
- Modify: `lib/features/document_scan/services/cunning_scan_import.dart` (add the two flow functions)
- Modify: `CLAUDE.md` ("Document scanning" paragraph)

**Interfaces:**
- Consumes: `importCunningScan` (Task 3); `GlobalSettings.scannerEngine` (Task 1); `DocumentScannerCubit.createDocumentScan/persistDocumentScan/discardDocumentScanDraft/refreshDocumentScanFromScanner`; `showGenericError`.
- Produces: `Future<void> startCunningScan(BuildContext context)` and `Future<void> addPagesWithCunning(BuildContext context, DocumentScan documentScan)` in `cunning_scan_import.dart`.

- [ ] **Step 1:** Implement `startCunningScan`:
  - Call `createDocumentScan(persist: false)`, then `importCunningScan`.
  - If pages came back, call `persistDocumentScan(scan.copyWith(pages: pages))`.
  - Otherwise, and also on `CunningDocumentScannerException`, call `discardDocumentScanDraft(scan.id)`.
  - On the exception, also call `showGenericError` if `context.mounted`.
- [ ] **Step 2:** Implement `addPagesWithCunning`:
  - Import pages; if any came back, call `refreshDocumentScanFromScanner(id, [...documentScan.pages, ...pages])`.
  - On exception, call `showGenericError`.
- [ ] **Step 3:** In `scanner_page.dart`, the first statement of each method becomes `if (context.localStore.state.globalSettings.scannerEngine == ScannerEngine.cunning) return startCunningScan(context);` (respectively `addPagesWithCunning(context, documentScan)`). Change the method return types to `Future<void>` only if needed to return the call; otherwise `await` it and `return`.
- [ ] **Step 4:** Update CLAUDE.md's "Document scanning" note. It should say that Settings → Behavior → Document scanner picks cunning (default) or OpenCV, and that `cunning_scan_import.dart` turns cunning images into draft pages.
- [ ] **Step 5:** Run `./flutter/bin/dart analyze lib/features/document_scan lib/features/settings`. Expected: no new issues. Run `./flutter/bin/flutter test test/src/features`. Expected: all PASS.
- [ ] **Step 6: Commit**

```bash
git add lib/features/document_scan/view/scanner_page.dart lib/features/document_scan/services/cunning_scan_import.dart CLAUDE.md
git commit -m "feat: open cunning or OpenCV scanner per setting"
```

### Task 5: Verify on the Pixel 7

- [ ] **Step 1:** Run `./flutter/bin/dart analyze`. Expected: 0 errors; warnings only from upstream's 10 known issues. Run `./flutter/bin/flutter test`. Expected: only upstream's 2 known failures.
- [ ] **Step 2:** Build with `./flutter/bin/flutter build apk --debug --target-platform android-arm64`. Re-sign it to the scratchpad with `~/.android/debug.keystore` (alias `androiddebugkey`, password `android`) using Android Studio's JBR `java -jar build-tools/36.1.0/lib/apksigner.jar`. Install with `adb -s adb-2C091FDH200J1W-HyFerV._adb-tls-connect._tcp install -r`. Expected: `Success`.
- [ ] **Step 3: Manual checklist**
  - The settings tile shows "System scanner" by default.
  - A new cunning scan with 2 pages creates a draft with 2 pages.
  - Cancelling a new cunning scan leaves no new draft.
  - "Add pages" with cunning appends pages to an existing draft.
  - A cunning page opens in upstream's editor.
  - After switching to OpenCV, the upstream scanner opens.
  - A cunning draft uploads.
- [ ] **Step 4:** Remove the TEMP block from `pubspec.yaml`. Confirm `git status` is clean apart from untracked build output.
