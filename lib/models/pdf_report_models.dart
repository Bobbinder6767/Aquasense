import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../models/forecast_model.dart';
import '../models/rainfall_observed_model.dart';
import '../models/rainfall_prediction_model.dart';
import '../models/water_history_model.dart';
import '../repositories/groundwater_repository.dart';

/// Snapshot of an already-computed V1 groundwater prediction from the active
/// dashboard session. Never fabricated or fetched solely for reporting.
class V1PredictionSnapshot {
  const V1PredictionSnapshot({
    required this.predictedLevelMBgl,
    required this.districtLabel,
    this.month,
    this.season,
  });

  final double predictedLevelMBgl;
  final String districtLabel;
  final int? month;
  final String? season;
}

/// Deterministic scarcity screening assessment matching AquaSense's existing
/// `scarcityPoints` formula and bundled 2027 rainfall outlook values.
class ScarcityAssessmentSnapshot {
  const ScarcityAssessmentSnapshot({
    required this.score,
    required this.band,
    required this.facts,
    this.extractionPoints,
    this.trendPoints,
    this.rainfallPoints,
  });

  final int? score;
  final String band;
  final List<String> facts;
  final double? extractionPoints;
  final double? trendPoints;
  final double? rainfallPoints;
}

/// Complete district data bundle passed to the PDF report generator.
class PdfReportData {
  const PdfReportData({
    required this.district,
    required this.generatedAt,
    required this.isDemoMode,
    required this.history,
    required this.rainfallObservations,
    this.annualResource,
    required this.forecasts,
    this.v1Prediction,
    this.scarcityAssessment,
    this.rainfallPrediction,
    this.regionalRisks = const [],
    required this.recommendations,
    this.monitoringPeriod,
    required this.dataSourceSummary,
  });

  final District district;
  final DateTime generatedAt;
  final bool isDemoMode;
  final List<WaterHistory> history;
  final List<RainfallObserved> rainfallObservations;
  final AnnualResource? annualResource;
  final List<Forecast> forecasts;
  final V1PredictionSnapshot? v1Prediction;
  final ScarcityAssessmentSnapshot? scarcityAssessment;
  final RainfallPrediction? rainfallPrediction;
  final List<RegionalRisk> regionalRisks;
  final List<String> recommendations;
  final String? monitoringPeriod;
  final String dataSourceSummary;
}

/// Persisted metadata for a locally saved PDF report in "My Reports".
class SavedPdfReport {
  const SavedPdfReport({
    required this.id,
    required this.reportName,
    required this.fileName,
    required this.districtId,
    required this.districtName,
    required this.generatedAt,
    required this.isDemoMode,
    required this.userScope,
    required this.sizeBytes,
    this.filePath,
  });

  final String id;
  final String reportName;
  final String fileName;
  final String districtId;
  final String districtName;
  final DateTime generatedAt;
  final bool isDemoMode;
  final String userScope;
  final int sizeBytes;
  final String? filePath;

  Map<String, dynamic> toJson() => {
        'id': id,
        'reportName': reportName,
        'fileName': fileName,
        'districtId': districtId,
        'districtName': districtName,
        'generatedAt': generatedAt.toIso8601String(),
        'isDemoMode': isDemoMode,
        'userScope': userScope,
        'sizeBytes': sizeBytes,
        'filePath': filePath,
      };

  factory SavedPdfReport.fromJson(Map<String, dynamic> json) {
    return SavedPdfReport(
      id: (json['id'] ?? '').toString(),
      reportName: (json['reportName'] ?? 'AquaSense Groundwater Report')
          .toString(),
      fileName: (json['fileName'] ?? 'AquaSense_Report.pdf').toString(),
      districtId: (json['districtId'] ?? '').toString(),
      districtName: (json['districtName'] ?? 'Unknown District').toString(),
      generatedAt: DateTime.tryParse((json['generatedAt'] ?? '').toString()) ??
          DateTime.now(),
      isDemoMode: json['isDemoMode'] == true,
      userScope: (json['userScope'] ?? 'guest').toString(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      filePath: json['filePath']?.toString(),
    );
  }
}
