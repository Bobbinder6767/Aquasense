import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../models/pdf_report_models.dart';
import '../models/rainfall_prediction_model.dart';
import '../models/water_history_model.dart';
import '../widgets/rainfall_values.dart';
import '../widgets/scarcity_screen.dart';

/// Bundled 2027 quarterly rainfall outlook for a Maharashtra district.
class BundledRainfallOutlook {
  const BundledRainfallOutlook({
    required this.ridgeQuarterlyMm,
    required this.normalQuarterlyMm,
  });

  final List<double> ridgeQuarterlyMm;
  final List<double> normalQuarterlyMm;

  double get ridgeTotalMm => ridgeQuarterlyMm.reduce((a, b) => a + b);
  double get normalTotalMm => normalQuarterlyMm.reduce((a, b) => a + b);
  double? get deviationPct =>
      normalTotalMm > 0 ? 100 * (ridgeTotalMm / normalTotalMm - 1) : null;
}

/// Computes deterministic scarcity risk and bundled 2027 rainfall summaries
/// using the exact formulas and datasets already present in AquaSense.
class ScarcityAssessmentHelper {
  ScarcityAssessmentHelper._();

  static const List<String> _quarterLabels = ['Q1', 'Q2', 'Q3', 'Q4'];
  static const List<String> _quarterPeriods = [
    'Jan-Mar',
    'Apr-Jun',
    'Jul-Sep',
    'Oct-Dec',
  ];

  static ScarcityAssessmentSnapshot? compute({
    required String districtId,
    required bool isDemoMode,
    required List<WaterHistory> history,
    AnnualResource? annualResource,
  }) {
    if (isDemoMode) {
      return const ScarcityAssessmentSnapshot(
        score: null,
        band: 'Unavailable in Demo Mode',
        facts: [
          'Scarcity screening requires historical non-demo observations and 2025 annual extraction data.',
          'Turn off Demonstration Mode in Settings to compute deterministic scarcity classification.',
        ],
      );
    }

    final readings = <int, double>{};
    var sparse = false;
    for (final h in history) {
      final date = h.quarterStart;
      final depth = h.depthMBgl;
      if (date == null ||
          depth == null ||
          !depth.isFinite ||
          h.isDemo ||
          h.districtId != districtId) {
        continue;
      }
      readings[date.year * 4 + (date.month - 1) ~/ 3] = depth;
      if ((h.wellCount ?? 0) < 2) {
        sparse = true;
      }
    }

    final dates = readings.keys.toList()..sort();
    final changes = <double>[
      for (final k in dates)
        if (readings.containsKey(k - 4)) readings[k]! - readings[k - 4]!,
    ];
    final change = changes.length < 2
        ? null
        : changes.reduce((a, b) => a + b) / changes.length;

    final outlook = getBundled2027Outlook(districtId);
    final deviation = outlook?.deviationPct;

    final stage = annualResource?.stageOfExtractionPct;
    final validStage = stage != null &&
        stage.isFinite &&
        stage >= 0 &&
        annualResource?.referenceYear == 2025;

    final hasAllInputs = validStage && change != null && deviation != null;
    final score = hasAllInputs ? scarcityPoints(stage, change, deviation) : null;
    final extractionPts =
        hasAllInputs ? 60.0 * (stage / 100).clamp(0, 1) : null;
    final trendPts = hasAllInputs ? 25.0 * (change / 2).clamp(0, 1) : null;
    final rainPts =
        hasAllInputs ? 15.0 * (-deviation / 20).clamp(0, 1) : null;

    String quarterLabel(int k) => 'Q${k % 4 + 1} ${k ~/ 4}';

    final facts = <String>[
      validStage
          ? '2025 extraction stage: ${stage.toStringAsFixed(2)}%'
          : 'Missing valid 2025 annual extraction stage.',
      if (dates.isNotEmpty)
        'Depth observation span: ${quarterLabel(dates.first)} to ${quarterLabel(dates.last)}',
      change == null
          ? 'Need at least two same-quarter annual depth pairs (found ${changes.length}).'
          : 'Mean annual depth change: ${change.toStringAsFixed(2)} m/year across ${changes.length} pairs (positive = deeper water table).',
      if (sparse)
        'Limited well coverage: some quarters rely on a single well or an unknown well count.',
      deviation == null
          ? 'Bundled 2027 seasonal rainfall outlook is unavailable for this district.'
          : '2027 bundled rainfall outlook deviation: ${deviation.toStringAsFixed(1)}% vs historical seasonal medians.',
    ];

    return ScarcityAssessmentSnapshot(
      score: score,
      band: _bandForScore(score),
      facts: facts,
      extractionPoints: extractionPts,
      trendPoints: trendPts,
      rainfallPoints: rainPts,
    );
  }

  static BundledRainfallOutlook? getBundled2027Outlook(String districtId) {
    final ridge = ridgeByDistrict[districtId];
    final normal = rainfallByDistrict[districtId];
    if (!_isValidQuarterlyList(ridge) || !_isValidQuarterlyList(normal)) {
      return null;
    }
    return BundledRainfallOutlook(
      ridgeQuarterlyMm: List<double>.unmodifiable(ridge!),
      normalQuarterlyMm: List<double>.unmodifiable(normal!),
    );
  }

  /// Reuses the exact offline 2027 Ridge Regression + NASA POWER MERRA-2
  /// seasonal median structure from `RainfallOutlook`.
  static RainfallPrediction? buildOfflineRainfallPrediction(District district) {
    final medians = rainfallByDistrict[district.districtId];
    final ridge = ridgeByDistrict[district.districtId];
    if (!_isValidQuarterlyList(medians) || !_isValidQuarterlyList(ridge)) {
      return null;
    }

    final quarters = List<RainfallQuarterPrediction>.generate(4, (i) {
      return RainfallQuarterPrediction(
        quarter: _quarterLabels[i],
        period: _quarterPeriods[i],
        predictedRainfallMm: ridge![i],
        historicalMedianMm: medians![i],
        historicalMaeMm: ridgeErrors[i],
      );
    }, growable: false);

    final annualPred = double.parse(
      ridge!.fold<double>(0, (a, b) => a + b).toStringAsFixed(1),
    );
    final annualMed = double.parse(
      medians!.fold<double>(0, (a, b) => a + b).toStringAsFixed(1),
    );
    final double? dev = annualMed > 0
        ? double.parse(
            (((annualPred - annualMed) / annualMed) * 100.0).toStringAsFixed(1),
          )
        : null;

    final status = dev == null
        ? 'baseline_unavailable'
        : dev < -10.0
            ? 'below_baseline'
            : dev > 10.0
                ? 'above_baseline'
                : 'near_baseline';

    return RainfallPrediction(
      districtId: district.districtId,
      district: district.name,
      year: 2027,
      model: 'Ridge Regression',
      modelVersion: 'rain-v1',
      unit: 'mm',
      predictionType: 'seasonal_outlook',
      inferenceMode: 'offline_precomputed',
      dataThrough: '2025-12',
      quarters: quarters,
      annualPredictedRainfallMm: annualPred,
      annualHistoricalMedianSumMm: annualMed,
      deviationPercentage: dev,
      rainfallStatus: status,
      isOfflineFallback: true,
    );
  }

  static bool _isValidQuarterlyList(List<double>? values) =>
      values != null &&
      values.length == 4 &&
      values.every((v) => v.isFinite && v >= 0);

  static String _bandForScore(int? score) {
    if (score == null) return 'Unranked';
    if (score <= 25) return 'Low';
    if (score <= 50) return 'Moderate';
    if (score <= 75) return 'High';
    return 'Severe';
  }
}
