/// Which camera scanner the app opens when scanning documents.
enum ScannerEngine {
  /// `cunning_document_scanner`: Google ML Kit on Android, VisionKit on iOS.
  cunning,

  /// Upstream's built-in OpenCV scanner.
  opencv,
}
