import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'report_platform_interface.dart';

ReportPlatformHelper createReportPlatformHelper() => _IoReportPlatformHelper();

class _IoReportPlatformHelper implements ReportPlatformHelper {
  @override
  bool get isWebPlatform => false;

  Future<Directory> _ensureReportsDir() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final reportsDir = Directory('${docsDir.path}${Platform.pathSeparator}aquasense_reports');
    if (!await reportsDir.exists()) {
      await reportsDir.create(recursive: true);
    }
    return reportsDir;
  }

  @override
  Future<String?> persistLocalCopy({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final dir = await _ensureReportsDir();
    final sanitized = _sanitizeFileName(fileName);
    final file = File('${dir.path}${Platform.pathSeparator}$sanitized');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<bool> localFileExists(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return false;
    return File(filePath).exists();
  }

  @override
  Future<Uint8List?> readLocalFile(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return null;
    final file = File(filePath);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  @override
  Future<void> deleteLocalFile(String? filePath) async {
    if (filePath == null || filePath.trim().isEmpty) return;
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<ReportActionResult> saveToDevice({
    required String fileName,
    required Uint8List bytes,
  }) async {
    try {
      final sanitized = _sanitizeFileName(fileName);
      final savedUri = await FilePicker.saveFile(
        dialogTitle: 'Save AquaSense PDF Report',
        fileName: sanitized,
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (savedUri == null) {
        return const ReportActionResult(
          success: false,
          cancelled: true,
          message: 'Save cancelled.',
        );
      }
      final displayPath =
          savedUri.scheme == 'file' ? savedUri.toFilePath() : savedUri.toString();
      return ReportActionResult(
        success: true,
        savedLocation: displayPath,
        message: 'Report saved to device.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Unable to save PDF to device: $error',
      );
    }
  }

  @override
  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async {
    try {
      final resolvedPath = await _resolveReadableFilePath(
        fileName: fileName,
        filePath: filePath,
        bytes: bytes,
      );
      if (resolvedPath == null) {
        return const ReportActionResult(
          success: false,
          message: 'Local PDF file is missing or unavailable.',
        );
      }

      final result = await OpenFilex.open(
        resolvedPath,
        type: 'application/pdf',
      );
      if (result.type == ResultType.done) {
        return const ReportActionResult(
          success: true,
          message: 'Opened PDF in external viewer.',
        );
      }
      if (result.type == ResultType.noAppToOpen) {
        return const ReportActionResult(
          success: false,
          message: 'No PDF viewer app is installed on this device.',
        );
      }
      if (result.type == ResultType.fileNotFound) {
        return const ReportActionResult(
          success: false,
          message: 'The PDF file could not be found on this device.',
        );
      }
      return ReportActionResult(
        success: false,
        message: result.message.trim().isNotEmpty
            ? result.message
            : 'Could not open PDF externally.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Could not open PDF externally: $error',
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
    try {
      final resolvedPath = await _resolveReadableFilePath(
        fileName: fileName,
        filePath: filePath,
        bytes: bytes,
      );
      if (resolvedPath == null) {
        return const ReportActionResult(
          success: false,
          message: 'Local PDF file is missing and cannot be shared.',
        );
      }

      final shareResult = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile(
              resolvedPath,
              mimeType: 'application/pdf',
              name: _sanitizeFileName(fileName),
            ),
          ],
          subject: subject,
          text: text,
        ),
      );
      if (shareResult.status == ShareResultStatus.dismissed) {
        return const ReportActionResult(
          success: false,
          cancelled: true,
          message: 'Share dismissed.',
        );
      }
      return const ReportActionResult(
        success: true,
        message: 'PDF shared.',
      );
    } catch (error) {
      return ReportActionResult(
        success: false,
        message: 'Unable to share PDF: $error',
      );
    }
  }

  Future<String?> _resolveReadableFilePath({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async {
    if (filePath != null && filePath.trim().isNotEmpty) {
      final existing = File(filePath);
      if (await existing.exists()) {
        return existing.path;
      }
    }
    if (bytes != null) {
      final tempDir = await getTemporaryDirectory();
      final sanitized = _sanitizeFileName(fileName);
      final tempFile = File('${tempDir.path}${Platform.pathSeparator}$sanitized');
      await tempFile.writeAsBytes(bytes, flush: true);
      return tempFile.path;
    }
    return null;
  }

  static String _sanitizeFileName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.toLowerCase().endsWith('.pdf') ? cleaned : '$cleaned.pdf';
  }
}
