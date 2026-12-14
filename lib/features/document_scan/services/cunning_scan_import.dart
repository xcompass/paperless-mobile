// Fork-only: lets `cunning_document_scanner` (ML Kit / VisionKit) feed
// upstream's document scan drafts. Kept in its own file so upstream merges
// touch as little of this as possible.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cunning_document_scanner/cunning_document_scanner.dart'
    as cunning;
import 'package:flutter/painting.dart' show decodeImageFromList;
import 'package:paperless_mobile/features/document_scan/model/document_scan.dart';
import 'package:paperless_mobile/features/scanner/models/document_frame.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';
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
    await cleanCache();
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
