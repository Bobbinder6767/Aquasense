import '../models/annual_resource_model.dart';
import '../models/rainfall_observed_model.dart';
import '../models/water_history_model.dart';

/// Generates transparent, deterministic, rule-based groundwater conservation
/// suggestions from official extraction assessments and historical observations.
///
/// These recommendations are strictly rule-based and never AI-generated.
class ConservationAdvisor {
  ConservationAdvisor._();

  static List<String> buildRecommendations({
    required String districtName,
    AnnualResource? annualResource,
    WaterHistory? latestDepthRecord,
    double? depthTrendPerYear,
    RainfallObserved? latestRainfall,
  }) {
    final suggestions = <String>[];
    final category =
        annualResource?.extractionCategory ?? ExtractionCategory.unknown;
    final stagePct = annualResource?.stageOfExtractionPct;
    final stageLabel =
        stagePct != null ? '${stagePct.toStringAsFixed(2)}%' : null;

    switch (category) {
      case ExtractionCategory.overExploited:
        suggestions.add(
          'Over-Exploited extraction status'
          '${stageLabel != null ? ' ($stageLabel)' : ''}: '
          'enforce strict groundwater pumping caps and mandate micro-irrigation for water-intensive crops.',
        );
        suggestions.add(
          'Prioritize artificial aquifer recharge using check dams, percolation tanks, and farm ponds across $districtName.',
        );
      case ExtractionCategory.critical:
        suggestions.add(
          'Critical extraction status'
          '${stageLabel != null ? ' ($stageLabel)' : ''}: '
          'restrict new borewell drilling and transition high-demand irrigation to drip or sprinkler systems.',
        );
        suggestions.add(
          'Expand rooftop rainwater harvesting and conjunctive surface-water scheduling before dry quarters.',
        );
      case ExtractionCategory.semiCritical:
        suggestions.add(
          'Semi-Critical extraction status'
          '${stageLabel != null ? ' ($stageLabel)' : ''}: '
          'adopt seasonal crop planning and scheduled irrigation to stay below the 70% extraction threshold.',
        );
        suggestions.add(
          'Desilt community recharge pits and village tanks ahead of monsoon quarters to sustain aquifer recovery.',
        );
      case ExtractionCategory.safe:
        suggestions.add(
          'Safe extraction status'
          '${stageLabel != null ? ' ($stageLabel)' : ''}: '
          'maintain current sustainable withdrawal limits and continue routine quarterly monitoring.',
        );
        suggestions.add(
          'Protect natural recharge zones and watershed vegetation to preserve long-term groundwater balance.',
        );
      case ExtractionCategory.unknown:
        suggestions.add(
          'Annual extraction classification is unavailable for $districtName: '
          'apply precautionary groundwater metering and seasonal recharge maintenance.',
        );
    }

    if (depthTrendPerYear != null) {
      if (depthTrendPerYear > 0.1) {
        suggestions.add(
          'Historical depth trend indicates declining water levels '
          '(+${depthTrendPerYear.toStringAsFixed(2)} m/year BGL): '
          'reduce dry-season extraction and expand recharge trenches.',
        );
      } else if (depthTrendPerYear < -0.1) {
        suggestions.add(
          'Historical depth trend shows water-level recovery '
          '(${depthTrendPerYear.toStringAsFixed(2)} m/year BGL): '
          'sustain recharge structures to lock in aquifer gains.',
        );
      }
    }

    if (latestRainfall != null && latestRainfall.hasIncompleteCoverage) {
      suggestions.add(
        'Latest rainfall record (${latestRainfall.quarterLabel()}) has partial coverage '
        '(${latestRainfall.reportingDays} of ${latestRainfall.quarterDays} days): '
        'cross-check local gauge totals before allocating irrigation quotas.',
      );
    }

    if (latestDepthRecord?.wellCount != null &&
        latestDepthRecord!.wellCount! < 15) {
      suggestions.add(
        'Latest observation (${latestDepthRecord.quarterLabel()}) relies on '
        '${latestDepthRecord.wellCount} monitoring wells: supplement planning with local piezometer readings.',
      );
    }

    return suggestions;
  }
}
