import 'dart:ui';

import 'package:cunning_document_scanner/cunning_document_scanner.dart'
    show CunningDocumentScannerException;
import 'package:flutter_test/flutter_test.dart';
import 'package:paperless_mobile/features/document_scan/cubit/document_scanner_cubit.dart';
import 'package:paperless_mobile/features/document_scan/model/document_scan.dart';
import 'package:paperless_mobile/features/document_scan/services/cunning_scan_import.dart';
import 'package:paperless_mobile/features/scanner/models/scan_result.dart';

class FakeDocumentScannerCubit extends Fake implements DocumentScannerCubit {
  final draft = DocumentScan(
    id: 'new-draft',
    directoryPath: '/drafts/new-draft',
    createdAt: DateTime(2026, 12, 14),
  );
  bool? createdWithPersist;
  DocumentScan? persisted;
  final List<String> discarded = [];
  final Map<String, List<ScanResult>> refreshed = {};

  @override
  Future<DocumentScan> createDocumentScan({bool persist = true}) async {
    createdWithPersist = persist;
    return draft;
  }

  @override
  Future<void> persistDocumentScan(DocumentScan documentScan) async {
    persisted = documentScan;
  }

  @override
  Future<void> discardDocumentScanDraft(String documentScanId) async {
    discarded.add(documentScanId);
  }

  @override
  Future<void> refreshDocumentScanFromScanner(
    String documentScanId,
    List<ScanResult> pages,
  ) async {
    refreshed[documentScanId] = pages;
  }
}

ScanResult page(String name) =>
    buildImportedPage(fileName: name, imageSize: const Size(10, 10));

void main() {
  late FakeDocumentScannerCubit cubit;
  late List<Object> errors;

  void recordError(Object error, StackTrace stackTrace) => errors.add(error);

  setUp(() {
    cubit = FakeDocumentScannerCubit();
    errors = [];
  });

  group('runNewCunningScan', () {
    test('persists an unsaved draft with the imported pages', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => [page('a.jpg'), page('b.jpg')],
      );

      expect(cubit.createdWithPersist, isFalse);
      expect(cubit.persisted?.id, 'new-draft');
      expect(cubit.persisted?.pages.map((p) => p.editedFileName), [
        'a.jpg',
        'b.jpg',
      ]);
      expect(cubit.discarded, isEmpty);
    });

    test('discards the draft when cancelled', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => null,
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
      expect(errors, isEmpty);
    });

    test('discards the draft when no pages come back', () async {
      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => [],
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
    });

    test('discards the draft and reports scanner errors', () async {
      const error = CunningDocumentScannerException(
        'Permission not granted',
        code: 'permission_denied',
      );

      await runNewCunningScan(
        cubit: cubit,
        onError: recordError,
        importScan: (_) async => throw error,
      );

      expect(cubit.persisted, isNull);
      expect(cubit.discarded, ['new-draft']);
      expect(errors, [error]);
    });
  });

  group('runAddPagesWithCunning', () {
    final existing = DocumentScan(
      id: 'existing',
      directoryPath: '/drafts/existing',
      createdAt: DateTime(2026, 12, 1),
      pages: [page('old.jpg')],
    );

    test('appends the new pages after the existing ones', () async {
      await runAddPagesWithCunning(
        cubit: cubit,
        documentScan: existing,
        onError: recordError,
        importScan: (_) async => [page('new.jpg')],
      );

      expect(cubit.refreshed['existing']?.map((p) => p.editedFileName), [
        'old.jpg',
        'new.jpg',
      ]);
    });

    test('leaves the draft alone when cancelled', () async {
      await runAddPagesWithCunning(
        cubit: cubit,
        documentScan: existing,
        onError: recordError,
        importScan: (_) async => null,
      );

      expect(cubit.refreshed, isEmpty);
      expect(cubit.discarded, isEmpty);
    });

    test('reports scanner errors without touching the draft', () async {
      const error = CunningDocumentScannerException('Scanner failed');

      await runAddPagesWithCunning(
        cubit: cubit,
        documentScan: existing,
        onError: recordError,
        importScan: (_) async => throw error,
      );

      expect(cubit.refreshed, isEmpty);
      expect(cubit.discarded, isEmpty);
      expect(errors, [error]);
    });
  });
}
