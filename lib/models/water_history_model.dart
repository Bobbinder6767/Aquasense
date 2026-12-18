/// Represents a quarterly groundwater & climate observation from `water_history`.
class WaterHistory {
  final String districtId;
  final DateTime? quarterStart;
  final double? depthMBgl;
  final int? wellCount;
  final double? rainfallMm;
  final double? consumptionMld;
  final String? source;
  final bool isDemo;

  const WaterHistory({
    required this.districtId,
    this.quarterStart,
    this.depthMBgl,
    this.wellCount,
    this.rainfallMm,
    this.consumptionMld,
    this.source,
    required this.isDemo,
  });

  factory WaterHistory.fromJson(Map<String, dynamic> json) {
    return WaterHistory(
      districtId: (json['district_id'] ?? '').toString(),
      quarterStart: _toDateTime(json['quarter_start']),
      depthMBgl: _toDouble(json['depth_m_bgl']),
      wellCount: _toInt(json['well_count']),
      rainfallMm: _toDouble(json['rainfall_mm']),
      consumptionMld: _toDouble(json['consumption_mld']),
      source: json['source']?.toString(),
      isDemo: _toBool(json['is_demo']),
    );
  }

  /// Formats [quarterStart] as a quarterly label such as `Q1 2024` or `Q1 '24`.
  String quarterLabel({bool shortYear = false}) {
    final date = quarterStart;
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
