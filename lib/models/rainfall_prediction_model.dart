import 'model_parsing.dart';

/// Quarterly rainfall prediction entry returned by `/rainfall/predict`.
class RainfallQuarterPrediction {
  final String quarter;
  final String period;
  final double predictedRainfallMm;
  final double historicalMedianMm;
  final double historicalMaeMm;

  const RainfallQuarterPrediction({
    required this.quarter,
    required this.period,
    required this.predictedRainfallMm,
    required this.historicalMedianMm,
    required this.historicalMaeMm,
  });

  factory RainfallQuarterPrediction.fromJson(Map<String, dynamic> json) {
    final predicted = ModelParsing.toDouble(json['predicted_rainfall_mm']);
    final median = ModelParsing.toDouble(json['historical_median_mm']);
    final mae = ModelParsing.toDouble(json['historical_mae_mm']);

    if (predicted == null || median == null || mae == null) {
      throw const FormatException('Invalid quarterly rainfall numeric fields.');
    }

    return RainfallQuarterPrediction(
      quarter: (json['quarter'] ?? '').toString(),
      period: (json['period'] ?? '').toString(),
      predictedRainfallMm: predicted < 0 ? 0.0 : predicted,
      historicalMedianMm: median < 0 ? 0.0 : median,
      historicalMaeMm: mae < 0 ? 0.0 : mae,
    );
  }
}

/// Complete district rainfall prediction response (dynamic API or explicit offline fallback).
class RainfallPrediction {
  final String districtId;
  final String district;
  final int year;
  final String model;
  final String modelVersion;
  final String unit;
  final String predictionType;
  final String inferenceMode;
  final String dataThrough;
  final List<RainfallQuarterPrediction> quarters;
  final double annualPredictedRainfallMm;
  final double annualHistoricalMedianSumMm;
  final double? deviationPercentage;
  final String rainfallStatus;
  final bool isOfflineFallback;

  const RainfallPrediction({
    required this.districtId,
    required this.district,
    required this.year,
    required this.model,
    required this.modelVersion,
    required this.unit,
    required this.predictionType,
    required this.inferenceMode,
    required this.dataThrough,
    required this.quarters,
    required this.annualPredictedRainfallMm,
    required this.annualHistoricalMedianSumMm,
    required this.deviationPercentage,
    required this.rainfallStatus,
    this.isOfflineFallback = false,
  });

  factory RainfallPrediction.fromJson(Map<String, dynamic> json) {
    final rawQuarters = json['quarters'];
    if (rawQuarters is! List || rawQuarters.length != 4) {
      throw const FormatException('Expected 4 quarterly rainfall entries.');
    }

    final parsedQuarters = rawQuarters.map((item) {
      if (item is! Map) {
        throw const FormatException('Invalid quarter object in response.');
      }
      return RainfallQuarterPrediction.fromJson(
        Map<String, dynamic>.from(item),
      );
    }).toList(growable: false);

    final annualPred =
        ModelParsing.toDouble(json['annual_predicted_rainfall_mm']);
    final annualMed =
        ModelParsing.toDouble(json['annual_historical_median_sum_mm']);
    final year = ModelParsing.toInt(json['year']);

    if (annualPred == null || annualMed == null || year == null) {
      throw const FormatException('Missing required annual rainfall fields.');
    }

    return RainfallPrediction(
      districtId: (json['district_id'] ?? '').toString(),
      district: (json['district'] ?? '').toString(),
      year: year,
      model: (json['model'] ?? 'Ridge Regression').toString(),
      modelVersion: (json['model_version'] ?? 'rain-v1').toString(),
      unit: (json['unit'] ?? 'mm').toString(),
      predictionType: (json['prediction_type'] ?? 'seasonal_outlook').toString(),
      inferenceMode: (json['inference_mode'] ?? 'on_demand').toString(),
      dataThrough: (json['data_through'] ?? '2025-12').toString(),
      quarters: parsedQuarters,
      annualPredictedRainfallMm: annualPred < 0 ? 0.0 : annualPred,
      annualHistoricalMedianSumMm: annualMed < 0 ? 0.0 : annualMed,
      deviationPercentage: ModelParsing.toDouble(json['deviation_percentage']),
      rainfallStatus: (json['rainfall_status'] ?? 'near_baseline').toString(),
      isOfflineFallback: false,
    );
  }
}

/// Summary metadata returned by `/rainfall/health`.
class RainfallHealthStatus {
  final bool healthy;
  final bool modelLoaded;
  final bool historicalDatasetLoaded;
  final String modelVersion;
  final int supportedDistrictCount;
  final List<int> availableForecastYears;

  const RainfallHealthStatus({
    required this.healthy,
    required this.modelLoaded,
    required this.historicalDatasetLoaded,
    required this.modelVersion,
    required this.supportedDistrictCount,
    required this.availableForecastYears,
  });

  factory RainfallHealthStatus.fromJson(Map<String, dynamic> json) {
    final yearsRaw = json['available_forecast_years'];
    final years = yearsRaw is List
        ? yearsRaw
            .map((e) => ModelParsing.toInt(e))
            .whereType<int>()
            .toList(growable: false)
        : const <int>[];

    return RainfallHealthStatus(
      healthy: (json['status'] ?? '').toString().toLowerCase() == 'healthy',
      modelLoaded: ModelParsing.toBool(json['model_loaded']),
      historicalDatasetLoaded:
          ModelParsing.toBool(json['historical_dataset_loaded']),
      modelVersion: (json['model_version'] ?? 'rain-v1').toString(),
      supportedDistrictCount:
          ModelParsing.toInt(json['supported_district_count']) ?? 0,
      availableForecastYears: years,
    );
  }
}
