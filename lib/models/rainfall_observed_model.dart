import 'model_parsing.dart';

/// Represents a quarterly rainfall observation from `rainfall_observed`.
class RainfallObserved {
  final String districtId;
  final DateTime? quarterStart;
  final double? reportedMm;
  final int? reportingDays;
  final int? quarterDays;

  const RainfallObserved({
    required this.districtId,
    this.quarterStart,
    this.reportedMm,
    this.reportingDays,
    this.quarterDays,
  });

  factory RainfallObserved.fromJson(Map<String, dynamic> json) {
    return RainfallObserved(
      districtId: (json['district_id'] ?? '').toString(),
      quarterStart: ModelParsing.toDateTime(json['quarter_start']),
      reportedMm: ModelParsing.toDouble(json['reported_mm']),
      reportingDays: ModelParsing.toInt(json['reporting_days']),
      quarterDays: ModelParsing.toInt(json['quarter_days']),
    );
  }

  /// Whether fewer days were reported than exist in the quarter.
  bool get hasIncompleteCoverage {
    final reported = reportingDays;
    final total = quarterDays;
    if (reported == null || total == null || total <= 0) return false;
    return reported < total;
  }

  /// Whether reporting coverage metadata is present.
  bool get hasCoverageCounts =>
      reportingDays != null && quarterDays != null && quarterDays! > 0;

  /// Human-readable reporting coverage string, or null when missing.
  String? get coverageLabel {
    if (reportingDays == null || quarterDays == null) return null;
    return '$reportingDays of $quarterDays days reported';
  }

  /// Formats [quarterStart] as a quarterly label such as `Q2 2023` or `Q2 '23`.
  String quarterLabel({bool shortYear = false}) =>
      ModelParsing.quarterLabel(quarterStart, shortYear: shortYear);
}
