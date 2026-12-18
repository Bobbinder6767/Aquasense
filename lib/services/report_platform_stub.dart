import 'dart:typed_data';

import 'report_platform_interface.dart';

ReportPlatformHelper createReportPlatformHelper() => _StubReportPlatformHelper();

class _StubReportPlatformHelper implements ReportPlatformHelper {
  @override
  bool get isWebPlatform => false;

  @override
  Future<void> deleteLocalFile(String? filePath) async {}

  @override
  Future<bool> localFileExists(String? filePath) async => false;

  @override
  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async =>
      const ReportActionResult(
        success: false,
        message: 'Opening PDFs externally is unsupported on this platform.',
      );

  @override
  Future<String?> persistLocalCopy({
    required String fileName,
    required Uint8List bytes,
  }) async =>
      null;

  @override
  Future<Uint8List?> readLocalFile(String? filePath) async => null;

  @override
  Future<ReportActionResult> saveToDevice({
    required String fileName,
    required Uint8List bytes,
  }) async =>
      const ReportActionResult(
        success: false,
        message: 'Saving PDFs is unsupported on this platform.',
      );

  @override
  Future<ReportActionResult> sharePdf({
    required String fileName,
    required String subject,
    required String text,
    String? filePath,
    Uint8List? bytes,
  }) async =>
      const ReportActionResult(
        success: false,
        message: 'Sharing PDFs is unsupported on this platform.',
      );
}
