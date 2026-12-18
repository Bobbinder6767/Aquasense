import 'model_parsing.dart';

/// Normalized groundwater extraction assessment category from `annual_resources`.
enum ExtractionCategory {
  safe,
  semiCritical,
  critical,
  overExploited,
  unknown;

  static ExtractionCategory fromRaw(String? raw) {
    final normalized = raw
        ?.trim()
        .toLowerCase()
        .replaceAll('-', '_')
        .replaceAll(' ', '_');
    switch (normalized) {
      case 'safe':
        return ExtractionCategory.safe;
      case 'semi_critical':
      case 'semicritical':
        return ExtractionCategory.semiCritical;
      case 'critical':
        return ExtractionCategory.critical;
      case 'over_exploited':
      case 'overexploited':
        return ExtractionCategory.overExploited;
      default:
        return ExtractionCategory.unknown;
    }
  }

  String get label {
    switch (this) {
      case ExtractionCategory.safe:
        return 'Safe';
      case ExtractionCategory.semiCritical:
        return 'Semi-Critical';
      case ExtractionCategory.critical:
        return 'Critical';
      case ExtractionCategory.overExploited:
        return 'Over-Exploited';
      case ExtractionCategory.unknown:
        return 'Unknown';
    }
  }
}

/// Represents an annual groundwater resource assessment from `annual_resources`.
class AnnualResource {
  final String districtId;
  final int? referenceYear;
  final double? stageOfExtractionPct;
  final String? category;
  final String? source;

  const AnnualResource({
    required this.districtId,
    this.referenceYear,
    this.stageOfExtractionPct,
    this.category,
    this.source,
  });

  factory AnnualResource.fromJson(Map<String, dynamic> json) {
    return AnnualResource(
      districtId: (json['district_id'] ?? '').toString(),
      referenceYear: ModelParsing.toInt(json['reference_year']),
      stageOfExtractionPct:
          ModelParsing.toDouble(json['stage_of_extraction_pct']),
      category: json['category']?.toString(),
      source: json['source']?.toString(),
    );
  }

  ExtractionCategory get extractionCategory =>
      ExtractionCategory.fromRaw(category);

  /// Displays the exact normalized category label or raw database category.
  String get displayCategory {
    final parsed = extractionCategory;
    if (parsed != ExtractionCategory.unknown) {
      return parsed.label;
    }
    final raw = category?.trim() ?? '';
    return raw.isEmpty ? 'Unknown' : raw;
  }
}
