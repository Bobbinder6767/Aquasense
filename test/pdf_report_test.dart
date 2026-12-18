import 'dart:convert';
import 'dart:typed_data';

import 'package:aquavision/models/annual_resource_model.dart';
import 'package:aquavision/models/district_model.dart';
import 'package:aquavision/models/forecast_model.dart';
import 'package:aquavision/models/pdf_report_models.dart';
import 'package:aquavision/models/rainfall_observed_model.dart';
import 'package:aquavision/models/water_history_model.dart';
import 'package:aquavision/repositories/groundwater_repository.dart';
import 'package:aquavision/services/pdf_report_service.dart';
import 'package:aquavision/services/report_platform_interface.dart';
import 'package:aquavision/services/report_storage_service.dart';
import 'package:aquavision/services/scarcity_assessment_helper.dart';
import 'package:aquavision/widgets/pdf_report_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePlatformHelper implements ReportPlatformHelper {
  final Map<String, Uint8List> files = <String, Uint8List>{};
  int saveCalls = 0;
  int openCalls = 0;
  int shareCalls = 0;

  @override
  bool get isWebPlatform => false;

  @override
  Future<void> deleteLocalFile(String? filePath) async {
    if (filePath != null) {
      files.remove(filePath);
    }
  }

  @override
  Future<bool> localFileExists(String? filePath) async =>
      filePath != null && files.containsKey(filePath);

  @override
  Future<String?> persistLocalCopy({
    required String fileName,
    required Uint8List bytes,
  }) async {
    final path = '/tmp/aquasense_reports/$fileName';
    files[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List?> readLocalFile(String? filePath) async =>
      filePath == null ? null : files[filePath];

  @override
  Future<ReportActionResult> saveToDevice({
    required String fileName,
    required Uint8List bytes,
  }) async {
    saveCalls++;
    return ReportActionResult(
      success: true,
      savedLocation: '/storage/emulated/0/Download/$fileName',
      message: 'Report saved to device.',
    );
  }

  @override
  Future<ReportActionResult> openExternally({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async {
    openCalls++;
    return const ReportActionResult(
      success: true,
      message: 'Opened PDF in external viewer.',
    );
  }

  @override
  Future<ReportActionResult> sharePdf({
    required String fileName,
    required String subject,
    required String text,
    String? filePath,
    Uint8List? bytes,
  }) async {
    shareCalls++;
    return const ReportActionResult(
      success: true,
      message: 'PDF shared.',
    );
  }
}

class _StubRepository extends GroundwaterRepository {
  _StubRepository({bool isDemoMode = false}) : super(isDemoMode: isDemoMode);

  @override
  Future<List<WaterHistory>> getWaterHistory(String districtId) async => [
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2023, 1, 1),
          depthMBgl: 8.2,
          wellCount: 22,
          isDemo: isDemoMode,
        ),
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2024, 1, 1),
          depthMBgl: 8.7,
          wellCount: 24,
          isDemo: isDemoMode,
        ),
      ];

  @override
  Future<List<RainfallObserved>> getRainfallObserved(String districtId) async =>
      isDemoMode
          ? const []
          : [
              RainfallObserved(
                districtId: districtId,
                quarterStart: DateTime(2024, 7, 1),
                reportedMm: 610.5,
                reportingDays: 90,
                quarterDays: 92,
              ),
            ];

  @override
  Future<AnnualResource?> getLatestAnnualResource(String districtId) async =>
      isDemoMode
          ? null
          : AnnualResource(
              districtId: districtId,
              referenceYear: 2025,
              stageOfExtractionPct: 74.5,
              category: 'semi_critical',
            );

  @override
  Future<List<Forecast>> getForecastHistory(String districtId) async => [
        Forecast(
          districtId: districtId,
          asOf: DateTime(2025, 1, 1),
          targetQuarter: DateTime(2025, 4, 1),
          predictedDepthMBgl: 9.1,
          riskScore: 62,
          riskLevel: 'moderate',
          modelVersion: 'rf-v1',
          recommendation: 'Monitor dry-season demand.',
          isDemo: isDemoMode,
        ),
      ];
}

void main() {
  const pune = District(
    districtId: 'mh-pune',
    name: 'Pune',
    state: 'Maharashtra',
    latitude: 18.5204,
    longitude: 73.8567,
  );

  final sampleHistory = <WaterHistory>[
    WaterHistory(
      districtId: 'mh-pune',
      quarterStart: DateTime(2022, 1, 1),
      depthMBgl: 7.4,
      wellCount: 20,
      source: 'GSDA',
      isDemo: false,
    ),
    WaterHistory(
      districtId: 'mh-pune',
      quarterStart: DateTime(2023, 1, 1),
      depthMBgl: 8.1,
      wellCount: 21,
      source: 'GSDA',
      isDemo: false,
    ),
    WaterHistory(
      districtId: 'mh-pune',
      quarterStart: DateTime(2023, 4, 1),
      depthMBgl: 9.3,
      wellCount: 20,
      source: 'GSDA',
      isDemo: false,
    ),
    WaterHistory(
      districtId: 'mh-pune',
      quarterStart: DateTime(2024, 1, 1),
      depthMBgl: 8.9,
      wellCount: 22,
      source: 'GSDA',
      isDemo: false,
    ),
    WaterHistory(
      districtId: 'mh-pune',
      quarterStart: DateTime(2024, 4, 1),
      depthMBgl: 10.1,
      wellCount: 19,
      source: 'GSDA',
      isDemo: false,
    ),
  ];

  final sampleRainfall = <RainfallObserved>[
    RainfallObserved(
      districtId: 'mh-pune',
      quarterStart: DateTime(2024, 4, 1),
      reportedMm: 145.2,
      reportingDays: 88,
      quarterDays: 91,
    ),
    RainfallObserved(
      districtId: 'mh-pune',
      quarterStart: DateTime(2024, 7, 1),
      reportedMm: 695.0,
      reportingDays: 92,
      quarterDays: 92,
    ),
  ];

  const sampleResource = AnnualResource(
    districtId: 'mh-pune',
    referenceYear: 2025,
    stageOfExtractionPct: 78.4,
    category: 'semi_critical',
    source: 'CGWB 2025',
  );

  test('ScarcityAssessmentHelper computes deterministic score and demo fallback', () {
    final live = ScarcityAssessmentHelper.compute(
      districtId: 'mh-pune',
      isDemoMode: false,
      history: sampleHistory,
      annualResource: sampleResource,
    );
    expect(live, isNotNull);
    expect(live!.score, isNotNull);
    expect(live.band, isNot('Unranked'));

    final demo = ScarcityAssessmentHelper.compute(
      districtId: 'mh-pune',
      isDemoMode: true,
      history: sampleHistory,
      annualResource: sampleResource,
    );
    expect(demo!.score, isNull);
    expect(demo.band, 'Unavailable in Demo Mode');
  });

  test('PdfReportService generates valid PDF bytes for live and demo/empty data', () async {
    final liveBytes = await PdfReportService.generateReportPdf(
      PdfReportData(
        district: pune,
        generatedAt: DateTime(2026, 12, 18, 22, 30),
        isDemoMode: false,
        history: sampleHistory,
        rainfallObservations: sampleRainfall,
        annualResource: sampleResource,
        forecasts: [
          Forecast(
            districtId: 'mh-pune',
            asOf: DateTime(2025, 1, 1),
            targetQuarter: DateTime(2025, 4, 1),
            predictedDepthMBgl: 10.4,
            riskScore: 68,
            riskLevel: 'high',
            modelVersion: 'v1.2',
            recommendation: 'Limit dry-season pumping.',
            isDemo: false,
          ),
        ],
        v1Prediction: const V1PredictionSnapshot(
          predictedLevelMBgl: 10.25,
          districtLabel: 'Pune, Maharashtra',
          month: 5,
          season: 'Pre-Monsoon',
        ),
        scarcityAssessment: ScarcityAssessmentHelper.compute(
          districtId: 'mh-pune',
          isDemoMode: false,
          history: sampleHistory,
          annualResource: sampleResource,
        ),
        recommendations: const ['Adopt drip irrigation in semi-critical zones.'],
        monitoringPeriod: 'Q1 2022 to Q2 2024',
        dataSourceSummary: 'Historical mode test bundle',
      ),
    );

    expect(liveBytes.length, greaterThan(1500));
    expect(ascii.decode(liveBytes.sublist(0, 5)), '%PDF-');

    final emptyDemoBytes = await PdfReportService.generateReportPdf(
      PdfReportData(
        district: pune,
        generatedAt: DateTime(2026, 12, 18, 22, 35),
        isDemoMode: true,
        history: const [],
        rainfallObservations: const [],
        annualResource: null,
        forecasts: const [],
        v1Prediction: null,
        scarcityAssessment: ScarcityAssessmentHelper.compute(
          districtId: 'mh-pune',
          isDemoMode: true,
          history: const [],
          annualResource: null,
        ),
        recommendations: const [],
        monitoringPeriod: null,
        dataSourceSummary: 'Demo mode empty test',
      ),
    );

    expect(emptyDemoBytes.length, greaterThan(1000));
    expect(ascii.decode(emptyDemoBytes.sublist(0, 5)), '%PDF-');
  });

  test('ReportStorageService saves, reloads, delegates actions, and handles missing files', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final platform = _FakePlatformHelper();
    final storage = ReportStorageService(
      initialPreferences: prefs,
      platformHelper: platform,
    );

    final data = PdfReportData(
      district: pune,
      generatedAt: DateTime(2026, 12, 18, 23, 0),
      isDemoMode: false,
      history: sampleHistory,
      rainfallObservations: sampleRainfall,
      annualResource: sampleResource,
      forecasts: const [],
      recommendations: const ['Protect recharge zones.'],
      dataSourceSummary: 'Test',
    );
    final bytes = Uint8List.fromList([37, 80, 68, 70, 45, 49, 46, 52]);

    final saved = await storage.saveReportEntry(
      data: data,
      bytes: bytes,
      userScope: 'user-123',
    );

    expect(await storage.hasLocalFile(saved), isTrue);
    expect(await storage.readLocalBytes(saved), equals(bytes));

    final userReports = await storage.loadReports(userScope: 'user-123');
    final guestReports = await storage.loadReports(userScope: 'guest');
    expect(userReports.length, 1);
    expect(guestReports, isEmpty);

    final saveRes = await storage.saveToDevice(
      fileName: saved.fileName,
      bytes: bytes,
    );
    final openRes = await storage.openExternally(
      fileName: saved.fileName,
      filePath: saved.filePath,
      bytes: bytes,
    );
    final shareRes = await storage.sharePdf(
      fileName: saved.fileName,
      reportName: saved.reportName,
      districtName: saved.districtName,
      filePath: saved.filePath,
      bytes: bytes,
    );
    expect(saveRes.success, isTrue);
    expect(openRes.success, isTrue);
    expect(shareRes.success, isTrue);
    expect(platform.saveCalls, 1);
    expect(platform.openCalls, 1);
    expect(platform.shareCalls, 1);

    // Simulate deleted file on disk.
    platform.files.clear();
    expect(await storage.hasLocalFile(saved), isFalse);
    expect(await storage.readLocalBytes(saved), isNull);

    await storage.deleteReport(saved);
    expect(await storage.loadReports(userScope: 'user-123'), isEmpty);
  });

  testWidgets('PdfReportScreen generates PDF, opens preview, and manages My Reports', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = await SharedPreferences.getInstance();
    final platform = _FakePlatformHelper();
    final storage = ReportStorageService(
      initialPreferences: prefs,
      platformHelper: platform,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PdfReportScreen(
          repository: _StubRepository(),
          districts: const [pune],
          userScope: 'guest',
          initialDistrict: pune,
          initialHistory: sampleHistory,
          initialRainfall: sampleRainfall,
          initialAnnualResource: sampleResource,
          initialForecasts: const [],
          storageService: storage,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1. Select Maharashtra District'), findsOneWidget);
    expect(find.text('Pune, Maharashtra'), findsOneWidget);

    await tester.ensureVisible(find.text('Generate & Preview PDF Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate & Preview PDF Report'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    // Preview screen opened automatically with Open / Download / Share buttons.
    expect(find.text('Open'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);

    await tester.tap(find.text('Download'));
    await tester.pump();
    expect(platform.saveCalls, 1);

    await tester.tap(find.text('Share'));
    await tester.pump();
    expect(platform.shareCalls, 1);

    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(platform.openCalls, 1);

    // Return to My Reports tab and verify entry is persisted.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('My Reports'));
    await tester.pumpAndSettle();

    expect(find.text('Pune Groundwater & Scarcity Report'), findsOneWidget);
    expect(find.text('Saved locally'), findsOneWidget);

    // Simulate deleted file and verify graceful recovery dialog.
    platform.files.clear();
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('Report File Unavailable'), findsOneWidget);
    await tester.tap(find.text('Remove Entry'));
    await tester.pumpAndSettle();
    expect(find.text('No Generated Reports Yet'), findsOneWidget);
  });
}
