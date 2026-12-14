// Fork-only: lets `cunning_document_scanner` (ML Kit / VisionKit) feed
// upstream's document scan drafts. Kept in its own file so upstream merges
// touch as little of this as possible.
import 'dart:developer' as dev;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart'
    as cunning;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:paperless_mobile/core/extensions/context_extensions.dart';
import 'package:paperless_mobile/features/document_scan/cubit/document_scanner_cubit.dart';
import 'package:paperless_mobile/features/document_scan/model/document_scan.dart';
import 'package:paperless_mobile/features/document_scan/view/widgets/cunning_scan_progress.dart';
import 'package:paperless_mobile/features/scanner/models/document_frame.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';
import 'package:paperless_mobile/features/settings/model/scanner_engine.dart';
import 'package:paperless_mobile/helpers/message_helpers.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

const _maxPages = 100;
const _defaultBwThreshold = 10.0;
const _fallbackExtension = '.jpg';
const _uuid = Uuid();

/// Runs a scanner and returns the paths of the scanned page images, or null
/// if the user cancelled.
typedef CunningScanFn = Future<List<String>?> Function();

/// Opens the platform document scanner (camera only, page images only).
Future<List<String>?> scanWithCunning() async {
  final result = await cunning.CunningDocumentScanner.scanDocuments(
    noOfPages: _maxPages,
    scannerSource: cunning.ScannerSource.camera,
    output: cunning.ScanOutput.images,
    androidScannerMode: cunning.AndroidScannerMode.full,
  );
  return result?.images;
}

/// A draft page for an image the platform scanner already cropped: the crop
/// frame covers the whole image and no edits are applied.
ScanResult buildImportedPage({
  required String fileName,
  required ui.Size imageSize,
}) {
  return ScanResult(
    originalFileName: fileName,
    editedFileName: fileName,
    originalImageSize: imageSize,
    cropFrame: DocumentFrame(
      topLeft: ui.Offset.zero,
      topRight: ui.Offset(imageSize.width, 0),
      bottomRight: ui.Offset(imageSize.width, imageSize.height),
      bottomLeft: ui.Offset(0, imageSize.height),
    ),
    quarterTurns: 0,
    colorFilter: ScanColorFilter.none,
    bwThreshold: _defaultBwThreshold,
    enhanced: false,
  );
}

/// Scans with [scan] and copies every page into [documentScan]'s `original/`
/// and `edited/` directories under a fresh unique name.
///
/// Returns null if the user cancelled, otherwise the new pages (possibly
/// empty). The plugin's own cache is cleaned once the pages are copied.
Future<List<ScanResult>?> importCunningScan(
  DocumentScan documentScan, {
  CunningScanFn scan = scanWithCunning,
  Future<void> Function() cleanCache =
      cunning.CunningDocumentScanner.cleanCache,
}) async {
  final paths = await scan();
  if (paths == null) {
    return null;
  }
  try {
    await documentScan.originalDirectory.create(recursive: true);
    await documentScan.editedDirectory.create(recursive: true);
    return [
      for (final path in paths) await _importPage(documentScan, File(path)),
    ];
  } finally {
    await _cleanCacheBestEffort(cleanCache);
  }
}

/// The pages are already copied by now, so a failed cleanup must not turn a
/// good scan into an error; it only leaves files in the plugin's cache.
Future<void> _cleanCacheBestEffort(Future<void> Function() cleanCache) async {
  try {
    await cleanCache();
  } on cunning.CunningDocumentScannerException catch (error, stackTrace) {
    dev.log(
      'Could not clean the scanner cache.',
      name: 'cunning_scan_import',
      error: error,
      stackTrace: stackTrace,
    );
  }
}

Future<ScanResult> _importPage(DocumentScan documentScan, File source) async {
  final extension = p.extension(source.path);
  final fileName =
      'cunning_${_uuid.v4()}${extension.isEmpty ? _fallbackExtension : extension}';
  await source.copy(p.join(documentScan.originalDirectory.path, fileName));
  await source.copy(p.join(documentScan.editedDirectory.path, fileName));
  return buildImportedPage(
    fileName: fileName,
    imageSize: await _readImageSize(source),
  );
}

/// Imports scanned pages into a draft; see [importCunningScan].
typedef CunningImportFn =
    Future<List<ScanResult>?> Function(DocumentScan documentScan);

/// Reports a failed scan to the user.
typedef ScanErrorHandler = void Function(Object error, StackTrace stackTrace);

/// Whether the user chose cunning over upstream's OpenCV scanner in settings.
bool prefersCunningScanner(BuildContext context) {
  return context.localStore.state.globalSettings.scannerEngine ==
      ScannerEngine.cunning;
}

/// True from the moment a cunning scan starts until it is saved, cancelled
/// or fails. A scan started meanwhile (a double tap) is ignored.
final cunningScanInProgress = ValueNotifier<bool>(false);

/// Scans a new document with cunning from the scanner page, covering the page
/// with a progress overlay until the scan is saved or ends.
Future<void> startCunningScan(BuildContext context) async {
  if (cunningScanInProgress.value) {
    return;
  }
  final cubit = context.read<DocumentScannerCubit>();
  final onError = _errorReporter(context);
  await runWithScanProgress(
    context,
    () => runNewCunningScan(cubit: cubit, onError: onError),
  );
}

/// Creates an unsaved draft and fills it with scanned pages. The draft is
/// saved only if pages came back; otherwise it is discarded, so a cancelled
/// or failed scan never leaves an empty draft behind.
///
/// Does nothing while [inProgress] (by default [cunningScanInProgress]) says
/// another scan is running, and keeps it true until this one ends.
@visibleForTesting
Future<void> runNewCunningScan({
  required DocumentScannerCubit cubit,
  required ScanErrorHandler onError,
  CunningImportFn importScan = importCunningScan,
  ValueNotifier<bool>? inProgress,
}) async {
  final busy = inProgress ?? cunningScanInProgress;
  if (busy.value) {
    return;
  }
  busy.value = true;
  try {
    await _scanIntoNewDraft(cubit, onError, importScan);
  } finally {
    busy.value = false;
  }
}

Future<void> _scanIntoNewDraft(
  DocumentScannerCubit cubit,
  ScanErrorHandler onError,
  CunningImportFn importScan,
) async {
  final documentScan = await cubit.createDocumentScan(persist: false);
  try {
    final pages = await importScan(documentScan);
    if (pages != null && pages.isNotEmpty) {
      await cubit.persistDocumentScan(documentScan.copyWith(pages: pages));
      return;
    }
  } on cunning.CunningDocumentScannerException catch (error, stackTrace) {
    onError(error, stackTrace);
  } on FileSystemException catch (error, stackTrace) {
    onError(error, stackTrace);
  }
  await cubit.discardDocumentScanDraft(documentScan.id);
}

ScanErrorHandler _errorReporter(BuildContext context) {
  return (error, stackTrace) {
    if (context.mounted) {
      showGenericError(context, error, stackTrace);
    }
  };
}

/// Same decoding upstream's scanner uses, so the size matches the coordinate
/// space its page editor works in.
Future<ui.Size> _readImageSize(File file) async {
  final image = await decodeImageFromList(await file.readAsBytes());
  try {
    return ui.Size(image.width.toDouble(), image.height.toDouble());
  } finally {
    image.dispose();
  }
}
