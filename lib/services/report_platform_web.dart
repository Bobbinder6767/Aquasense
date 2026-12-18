import 'dart:js_interop';
import 'dart:typed_data';

import 'package:printing/printing.dart';
import 'package:web/web.dart' as web;

import 'report_platform_interface.dart';

ReportPlatformHelper createReportPlatformHelper() => _WebReportPlatformHelper();

class _WebReportPlatformHelper implements ReportPlatformHelper {
  @override
  bool get isWebPlatform => true;

  @override
  Future<void> deleteLocalFile(String? filePath) async {}

  @override
  Future<bool> localFileExists(String? filePath) async => false;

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
  }) async {
    try {
      _triggerBrowserDownload(fileName, bytes);
      return ReportActionResult(
        success: true,
        savedLocation: fileName,
        message: 'Browser download started for $fileName.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Unable to download PDF in browser: $error',
      );
    }
  }

  @override
  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async {
    if (bytes == null) {
      return const ReportActionResult(
        success: false,
        message:
            'Browser storage does not retain local file paths across sessions. Regenerate the report to open it.',
      );
    }
    try {
      final blob = web.Blob(
        [bytes.toJS].toJS,
        web.BlobPropertyBag(type: 'application/pdf'),
      );
      final url = web.URL.createObjectURL(blob);
      web.window.open(url, '_blank');
      Future<void>.delayed(const Duration(seconds: 30), () {
        web.URL.revokeObjectURL(url);
      });
      return const ReportActionResult(
        success: true,
        message: 'Opened PDF in a new browser tab.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Could not open PDF in browser tab: $error',
      );
    }
  }

  @override
  Future<ReportActionResult> sharePdf({
    required String fileName,
    required String subject,
    required String text,
    String? filePath,
    Uint8List? bytes,
  }) async {
    if (bytes == null) {
      return const ReportActionResult(
        success: false,
        message: 'Regenerate this report in the browser before sharing.',
      );
    }
    try {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
      return const ReportActionResult(
        success: true,
        message: 'Share / download triggered.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Unable to share PDF: $error',
      );
    }
  }

  void _triggerBrowserDownload(String fileName, Uint8List bytes) {
    final blob = web.Blob(
      [bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/pdf'),
    );
    final url = web.URL.createObjectURL(blob);
    final anchor = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(url);
  }
}
