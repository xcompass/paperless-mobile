import 'dart:io';
import 'dart:ui';

import 'package:cunning_document_scanner/cunning_document_scanner.dart'
    show CunningDocumentScannerException;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:paperless_mobile/features/document_scan/model/document_scan.dart';
import 'package:paperless_mobile/features/document_scan/services/cunning_scan_import.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late DocumentScan documentScan;

  Future<String> writeSourceImage(String name) async {
    final file = File(p.join(tempDir.path, 'plugin_cache', name));
    await file.create(recursive: true);
    await file.writeAsBytes(img.encodeJpg(img.Image(width: 40, height: 30)));
    return file.path;
  }

  Future<void> noCleanup() async {}

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cunning_import_test');
    final draftDir = Directory(p.join(tempDir.path, 'draft'));
    documentScan = DocumentScan(
      id: 'draft-1',
      directoryPath: draftDir.path,
      createdAt: DateTime(2026, 12, 14),
    );
    await documentScan.originalDirectory.create(recursive: true);
    await documentScan.editedDirectory.create(recursive: true);
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  test('buildImportedPage uses a full-image crop and neutral edits', () {
    final page = buildImportedPage(
      fileName: 'a.jpg',
      imageSize: const Size(40, 30),
    );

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

  test('returns null when the scanner is cancelled', () async {
    final pages = await importCunningScan(
      documentScan,
      scan: () async => null,
      cleanCache: noCleanup,
    );

    expect(pages, isNull);
    expect(documentScan.editedDirectory.listSync(), isEmpty);
  });

  test('returns empty list when scanner returns no images', () async {
    final pages = await importCunningScan(
      documentScan,
      scan: () async => <String>[],
      cleanCache: noCleanup,
    );

    expect(pages, isEmpty);
    expect(documentScan.editedDirectory.listSync(), isEmpty);
  });

  test('copies each image into original/ and edited/ with its size', () async {
    final sources = [
      await writeSourceImage('page1.jpg'),
      await writeSourceImage('page2.jpg'),
    ];

    final pages = await importCunningScan(
      documentScan,
      scan: () async => sources,
      cleanCache: noCleanup,
    );

    expect(pages, hasLength(2));
    for (final page in pages!) {
      expect(
        page.originalFile(documentScan.originalDirectory).existsSync(),
        isTrue,
      );
      expect(
        page.editedFile(documentScan.editedDirectory).existsSync(),
        isTrue,
      );
      expect(page.originalImageSize, const Size(40, 30));
      expect(p.extension(page.editedFileName), '.jpg');
    }
  });

  test('gives every page a unique file name', () async {
    final first = await importCunningScan(
      documentScan,
      scan: () async => [await writeSourceImage('page.jpg')],
      cleanCache: noCleanup,
    );
    final second = await importCunningScan(
      documentScan,
      scan: () async => [
        await writeSourceImage('page.jpg'),
        await writeSourceImage('other.jpg'),
      ],
      cleanCache: noCleanup,
    );

    final names = [...first!, ...second!].map((page) => page.editedFileName);
    expect(names.toSet(), hasLength(3));
    expect(documentScan.editedDirectory.listSync(), hasLength(3));
  });

  test('keeps the copied pages when cleaning the plugin cache fails', () async {
    final sources = [await writeSourceImage('page.jpg')];

    final pages = await importCunningScan(
      documentScan,
      scan: () async => sources,
      cleanCache: () async =>
          throw const CunningDocumentScannerException('Cache cleanup failed'),
    );

    expect(pages, hasLength(1));
    expect(documentScan.editedDirectory.listSync(), hasLength(1));
  });

  test('cleans the plugin cache after copying', () async {
    final sources = [await writeSourceImage('page.jpg')];
    var cleanCalls = 0;
    var filesExistedAtClean = false;

    await importCunningScan(
      documentScan,
      scan: () async => sources,
      cleanCache: () async {
        cleanCalls++;
        filesExistedAtClean =
            documentScan.editedDirectory.listSync().length == 1 &&
            documentScan.originalDirectory.listSync().length == 1;
      },
    );

    expect(cleanCalls, 1);
    expect(filesExistedAtClean, isTrue);
  });
}
