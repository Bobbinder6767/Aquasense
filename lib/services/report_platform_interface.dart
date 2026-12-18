import 'dart:typed_data';

/// Outcome of a platform PDF action (save, open externally, share).
class ReportActionResult {
  const ReportActionResult({
    required this.success,
    required this.message,
    this.savedLocation,
    this.cancelled = false,
  });

  final bool success;
  final String message;
  final String? savedLocation;
  final bool cancelled;
}

abstract class ReportPlatformHelper {
  bool get isWebPlatform;

  Future<String?> persistLocalCopy({
    required String fileName,
    required Uint8List bytes,
  });

  Future<bool> localFileExists(String? filePath);

  Future<Uint8List?> readLocalFile(String? filePath);

  Future<void> deleteLocalFile(String? filePath);

  Future<ReportActionResult> saveToDevice({
    required String fileName,
    required Uint8List bytes,
  });

  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  });

  Future<ReportActionResult> sharePdf({
    required String fileName,
    required String subject,
    required String text,
    String? filePath,
    Uint8List? bytes,
  });
}
