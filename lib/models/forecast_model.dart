import 'model_parsing.dart';

/// Normalized groundwater scarcity risk category.
enum RiskCategory {
  low,
  moderate,
  high,
  critical,
  unknown;

  static RiskCategory fromRaw(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'low':
        return RiskCategory.low;
      case 'moderate':
        return RiskCategory.moderate;
      case 'high':
        return RiskCategory.high;
      case 'critical':
        return RiskCategory.critical;
      default:
        return RiskCategory.unknown;
    }
  }

  String get label {
    switch (this) {
      case RiskCategory.low:
        return 'Low';
      case RiskCategory.moderate:
        return 'Moderate';
      case RiskCategory.high:
        return 'High';
      case RiskCategory.critical:
        return 'Critical';
      case RiskCategory.unknown:
        return 'Unknown';
    }
  }
}

/// Represents a quarterly forecast record from the `forecasts` table.
class Forecast {
  final String districtId;
  final DateTime? asOf;
  final DateTime? targetQuarter;
  final double? predictedDepthMBgl;
  final int? riskScore;
  final String? riskLevel;
  final String? modelVersion;
  final String? recommendation;
  final bool isDemo;

  const Forecast({
    required this.districtId,
    this.asOf,
    this.targetQuarter,
    this.predictedDepthMBgl,
    this.riskScore,
    this.riskLevel,
    this.modelVersion,
    this.recommendation,
    required this.isDemo,
  });

  factory Forecast.fromJson(Map<String, dynamic> json) {
    return Forecast(
      districtId: (json['district_id'] ?? '').toString(),
      asOf: ModelParsing.toDateTime(json['as_of']),
      targetQuarter: ModelParsing.toDateTime(json['target_quarter']),
      predictedDepthMBgl: ModelParsing.toDouble(json['predicted_depth_m_bgl']),
      riskScore: ModelParsing.toInt(json['risk_score']),
      riskLevel: json['risk_level']?.toString(),
      modelVersion: json['model_version']?.toString(),
      recommendation: json['recommendation']?.toString(),
      isDemo: ModelParsing.toBool(json['is_demo']),
    );
  }

  RiskCategory get riskCategory => RiskCategory.fromRaw(riskLevel);

  /// Formats [targetQuarter] as a quarterly label such as `Q1 2025` or `Q1 '25`.
  String targetQuarterLabel({bool shortYear = false}) =>
      ModelParsing.quarterLabel(targetQuarter, shortYear: shortYear);
}
