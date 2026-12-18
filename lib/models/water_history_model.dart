import 'model_parsing.dart';

/// Represents a quarterly groundwater & climate observation from `water_history`.
class WaterHistory {
  final String districtId;
  final DateTime? quarterStart;
  final double? depthMBgl;
  final int? wellCount;
  final double? rainfallMm;
  final int? rainfallDays;
  final int? quarterDays;
  final double? consumptionMld;
  final String? source;
  final bool isDemo;

  const WaterHistory({
    required this.districtId,
    this.quarterStart,
    this.depthMBgl,
    this.wellCount,
    this.rainfallMm,
    this.rainfallDays,
    this.quarterDays,
    this.consumptionMld,
    this.source,
    required this.isDemo,
  });

  factory WaterHistory.fromJson(Map<String, dynamic> json) {
    return WaterHistory(
      districtId: (json['district_id'] ?? '').toString(),
      quarterStart: ModelParsing.toDateTime(json['quarter_start']),
      depthMBgl: ModelParsing.toDouble(json['depth_m_bgl']),
      wellCount: ModelParsing.toInt(json['well_count']),
      rainfallMm: ModelParsing.toDouble(json['rainfall_mm']),
      rainfallDays: ModelParsing.toInt(json['rainfall_days']),
      quarterDays: ModelParsing.toInt(json['quarter_days']),
      consumptionMld: ModelParsing.toDouble(json['consumption_mld']),
      source: json['source']?.toString(),
      isDemo: ModelParsing.toBool(json['is_demo']),
    );
  }

  /// Formats [quarterStart] as a quarterly label such as `Q1 2024` or `Q1 '24`.
  String quarterLabel({bool shortYear = false}) =>
      ModelParsing.quarterLabel(quarterStart, shortYear: shortYear);
}
