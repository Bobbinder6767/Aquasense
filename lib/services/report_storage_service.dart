import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/pdf_report_models.dart';
import 'report_platform_interface.dart';
import 'report_platform_stub.dart'
    if (dart.library.io) 'report_platform_io.dart'
    if (dart.library.js_interop) 'report_platform_web.dart';

export 'report_platform_interface.dart' show ReportActionResult;

/// Manages saved PDF report metadata ("My Reports") and platform file actions.
class ReportStorageService {
  ReportStorageService({
    SharedPreferences? initialPreferences,
    ReportPlatformHelper? platformHelper,
  })  : _preferences = initialPreferences,
        _platform = platformHelper ?? createReportPlatformHelper();

  static const String _storageKey = 'aquasense_saved_pdf_reports_v1';
  static const int _maxStoredEntries = 40;

  SharedPreferences? _preferences;
  final ReportPlatformHelper _platform;

  bool get isWebPlatform => _platform.isWebPlatform;

  Future<SharedPreferences> _prefs() async =>
      _preferences ??= await SharedPreferences.getInstance();

  static String buildFileName({
    required String districtName,
    required DateTime generatedAt,
    required bool isDemoMode,
  }) {
    final slug = districtName
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final safeSlug = slug.isEmpty ? 'district' : slug;
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(generatedAt);
    final modeTag = isDemoMode ? '_demo' : '';
    return 'aquasense_$safeSlug${modeTag}_$stamp.pdf';
  }

  /// Persists an app-managed local PDF copy (on native platforms) and stores
  /// the report metadata in SharedPreferences for "My Reports".
  Future<SavedPdfReport> saveReportEntry({
    required PdfReportData data,
    required Uint8List bytes,
    required String userScope,
  }) async {
    final fileName = buildFileName(
      districtName: data.district.name,
      generatedAt: data.generatedAt,
      isDemoMode: data.isDemoMode,
    );

    String? localPath;
    try {
      localPath = await _platform.persistLocalCopy(
        fileName: fileName,
        bytes: bytes,
      );
    } catch (_) {
      localPath = null;
    }

    final entry = SavedPdfReport(
      id: '${data.generatedAt.microsecondsSinceEpoch}_${data.district.districtId}',
      reportName: '${data.district.name} Groundwater & Scarcity Report',
      fileName: fileName,
      districtId: data.district.districtId,
      districtName: data.district.displayLabel,
      generatedAt: data.generatedAt,
      isDemoMode: data.isDemoMode,
      userScope: userScope,
      sizeBytes: bytes.length,
      filePath: localPath,
    );

    final all = await _loadAllRawEntries();
    all.insert(0, entry);
    if (all.length > _maxStoredEntries) {
      final evicted = all.sublist(_maxStoredEntries);
      all.removeRange(_maxStoredEntries, all.length);
      for (final old in evicted) {
        try {
          await _platform.deleteLocalFile(old.filePath);
        } catch (_) {}
      }
    }
    await _saveAllRawEntries(all);
    return entry;
  }

  /// Loads saved reports for [userScope], newest first.
  Future<List<SavedPdfReport>> loadReports({required String userScope}) async {
    final all = await _loadAllRawEntries();
    final filtered = all
        .where((r) => r.userScope == userScope)
        .toList()
      ..sort((a, b) => b.generatedAt.compareTo(a.generatedAt));
    return filtered;
  }

  Future<bool> hasLocalFile(SavedPdfReport report) =>
      _platform.localFileExists(report.filePath);

  Future<Uint8List?> readLocalBytes(SavedPdfReport report) =>
      _platform.readLocalFile(report.filePath);

  Future<void> deleteReport(SavedPdfReport report) async {
    final all = await _loadAllRawEntries();
    all.removeWhere((item) => item.id == report.id);
    await _saveAllRawEntries(all);
    try {
      await _platform.deleteLocalFile(report.filePath);
    } catch (_) {}
  }

  Future<ReportActionResult> saveToDevice({
    required String fileName,
    required Uint8List bytes,
  }) =>
      _platform.saveToDevice(fileName: fileName, bytes: bytes);

  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) =>
      _platform.openExternally(
        fileName: fileName,
        filePath: filePath,
        bytes: bytes,
      );

  Future<ReportActionResult> sharePdf({
    required String fileName,
    required String reportName,
    required String districtName,
    String? filePath,
    Uint8List? bytes,
  }) =>
      _platform.sharePdf(
        fileName: fileName,
        subject: reportName,
        text: 'AquaSense groundwater monitoring & scarcity report for $districtName.',
        filePath: filePath,
        bytes: bytes,
      );

  Future<List<SavedPdfReport>> _loadAllRawEntries() async {
    final prefs = await _prefs();
    final rawList = prefs.getStringList(_storageKey) ?? const <String>[];
    final items = <SavedPdfReport>[];
    for (final raw in rawList) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          items.add(SavedPdfReport.fromJson(decoded));
        } else if (decoded is Map) {
          items.add(SavedPdfReport.fromJson(Map<String, dynamic>.from(decoded)));
        }
      } catch (_) {}
    }
    return items;
  }

  Future<void> _saveAllRawEntries(List<SavedPdfReport> entries) async {
    final prefs = await _prefs();
    final encoded = entries.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_storageKey, encoded);
  }
}
