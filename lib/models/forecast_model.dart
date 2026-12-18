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
      asOf: _toDateTime(json['as_of']),
      targetQuarter: _toDateTime(json['target_quarter']),
      predictedDepthMBgl: _toDouble(json['predicted_depth_m_bgl']),
      riskScore: _toInt(json['risk_score']),
      riskLevel: json['risk_level']?.toString(),
      modelVersion: json['model_version']?.toString(),
      recommendation: json['recommendation']?.toString(),
      isDemo: _toBool(json['is_demo']),
    );
  }

  RiskCategory get riskCategory => RiskCategory.fromRaw(riskLevel);

  /// Formats [targetQuarter] as a quarterly label such as `Q1 2025` or `Q1 '25`.
  String targetQuarterLabel({bool shortYear = false}) {
    final date = targetQuarter;
    if (date == null) return 'Unknown';
    final quarter = ((date.month - 1) ~/ 3) + 1;
    if (shortYear) {
      final yy = (date.year % 100).toString().padLeft(2, '0');
      return "Q$quarter '$yy";
    }
    return 'Q$quarter ${date.year}';
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime? _toDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }

  static bool _toBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) return value.toLowerCase() == 'true';
    return false;
  }
}
