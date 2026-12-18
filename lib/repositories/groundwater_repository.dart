import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../models/forecast_model.dart';
import '../models/rainfall_observed_model.dart';
import '../models/water_history_model.dart';
import '../services/supabase_service.dart';

/// Combined district summary for the Regional Groundwater Assessment view.
class RegionalRisk {
  final District district;
  final WaterHistory? latestHistory;
  final RainfallObserved? latestRainfall;
  final AnnualResource? annualResource;
  final Forecast? latestForecast;

  const RegionalRisk({
    required this.district,
    this.latestHistory,
    this.latestRainfall,
    this.annualResource,
    this.latestForecast,
  });

  RiskCategory get riskCategory =>
      latestForecast?.riskCategory ?? RiskCategory.unknown;

  ExtractionCategory get extractionCategory =>
      annualResource?.extractionCategory ?? ExtractionCategory.unknown;

  double? get stageOfExtractionPct => annualResource?.stageOfExtractionPct;
}

/// Repository for querying groundwater, rainfall, annual resources, and forecast
/// records from Supabase without mixing demo and real historical data.
class GroundwaterRepository {
  GroundwaterRepository({
    SupabaseClient? client,
    bool? isDemoMode,
  })  : _clientOverride = client,
        isDemoMode = isDemoMode ?? EnvConfig.isDemoMode;

  final SupabaseClient? _clientOverride;

  /// Active demo mode filter. Demo and real records are never mixed.
  final bool isDemoMode;

  SupabaseClient get _client => _clientOverride ?? SupabaseService.client;

  /// Returns a copy of this repository configured with [demoMode].
  GroundwaterRepository copyWithMode(bool demoMode) =>
      GroundwaterRepository(client: _clientOverride, isDemoMode: demoMode);

  /// Fetches Maharashtra districts ordered alphabetically by name.
  Future<List<District>> getDistricts() async {
    final rows = await _client
        .from('districts')
        .select('district_id, name, state, latitude, longitude')
        .order('name', ascending: true);

    final allDistricts = (rows as List<dynamic>)
        .map((row) => District.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();

    final maharashtraOnly = allDistricts
        .where((d) => (d.state ?? '').trim().toLowerCase() == 'maharashtra')
        .toList();

    final result = maharashtraOnly.isNotEmpty ? maharashtraOnly : allDistricts;
    result.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  /// Fetches quarterly historical records for [districtId], sorted chronologically.
  Future<List<WaterHistory>> getWaterHistory(String districtId) async {
    final rows = await _client
        .from('water_history')
        .select(
          'district_id, quarter_start, depth_m_bgl, well_count, '
          'rainfall_mm, rainfall_days, quarter_days, consumption_mld, source, is_demo',
        )
        .eq('district_id', districtId)
        .eq('is_demo', isDemoMode)
        .order('quarter_start', ascending: true);

    final history = (rows as List<dynamic>)
        .map((row) =>
            WaterHistory.fromJson(Map<String, dynamic>.from(row as Map)))
        .where((item) => item.isDemo == isDemoMode)
        .toList();

    history.sort((a, b) => _compareDates(a.quarterStart, b.quarterStart));
    return history;
  }

  /// Fetches quarterly rainfall observations from `rainfall_observed` independently.
  ///
  /// Returns empty in demonstration mode so real rainfall observations are
  /// never mixed with demo records.
  Future<List<RainfallObserved>> getRainfallObserved(String districtId) async {
    if (isDemoMode) return const [];

    final rows = await _client
        .from('rainfall_observed')
        .select(
          'district_id, quarter_start, reported_mm, reporting_days, quarter_days',
        )
        .eq('district_id', districtId)
        .order('quarter_start', ascending: true);

    final observations = (rows as List<dynamic>)
        .map((row) =>
            RainfallObserved.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();

    observations.sort((a, b) => _compareDates(a.quarterStart, b.quarterStart));
    return observations;
  }

  /// Fetches the latest annual resource assessment for [districtId].
  ///
  /// Returns null in demonstration mode so real extraction assessments are
  /// never mixed with demo records.
  Future<AnnualResource?> getLatestAnnualResource(String districtId) async {
    if (isDemoMode) return null;

    final row = await _client
        .from('annual_resources')
        .select(
          'district_id, reference_year, stage_of_extraction_pct, category, source',
        )
        .eq('district_id', districtId)
        .order('reference_year', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    return AnnualResource.fromJson(Map<String, dynamic>.from(row));
  }

  /// Fetches the most recent forecast record for [districtId].
  Future<Forecast?> getLatestForecast(String districtId) async {
    final row = await _client
        .from('forecasts')
        .select(
          'district_id, as_of, target_quarter, predicted_depth_m_bgl, '
          'risk_score, risk_level, model_version, recommendation, is_demo',
        )
        .eq('district_id', districtId)
        .eq('is_demo', isDemoMode)
        .order('as_of', ascending: false)
        .order('target_quarter', ascending: false)
        .limit(1)
        .maybeSingle();

    if (row == null) return null;
    final forecast = Forecast.fromJson(Map<String, dynamic>.from(row));
    return forecast.isDemo == isDemoMode ? forecast : null;
  }

  /// Fetches all forecast records for [districtId], sorted chronologically by target quarter.
  Future<List<Forecast>> getForecastHistory(String districtId) async {
    final rows = await _client
        .from('forecasts')
        .select(
          'district_id, as_of, target_quarter, predicted_depth_m_bgl, '
          'risk_score, risk_level, model_version, recommendation, is_demo',
        )
        .eq('district_id', districtId)
        .eq('is_demo', isDemoMode)
        .order('target_quarter', ascending: true)
        .order('as_of', ascending: true);

    final forecasts = (rows as List<dynamic>)
        .map((row) => Forecast.fromJson(Map<String, dynamic>.from(row as Map)))
        .where((item) => item.isDemo == isDemoMode)
        .toList();

    forecasts.sort((a, b) {
      final quarterCmp = _compareDates(a.targetQuarter, b.targetQuarter);
      if (quarterCmp != 0) return quarterCmp;
      return _compareDates(a.asOf, b.asOf);
    });

    return forecasts;
  }

  /// Fetches all districts paired with their latest water history, rainfall,
  /// annual resource assessment, and forecast in batched queries (no N+1).
  Future<List<RegionalRisk>> getRegionalRisks() async {
    final futures = <Future<dynamic>>[
      getDistricts(),
      _client
          .from('water_history')
          .select(
            'district_id, quarter_start, depth_m_bgl, well_count, '
            'rainfall_mm, rainfall_days, quarter_days, consumption_mld, source, is_demo',
          )
          .eq('is_demo', isDemoMode)
          .order('quarter_start', ascending: false)
          .limit(5000),
      _client
          .from('forecasts')
          .select(
            'district_id, as_of, target_quarter, predicted_depth_m_bgl, '
            'risk_score, risk_level, model_version, recommendation, is_demo',
          )
          .eq('is_demo', isDemoMode)
          .order('as_of', ascending: false)
          .order('target_quarter', ascending: false)
          .limit(2000),
      if (!isDemoMode) ...[
        _client
            .from('annual_resources')
            .select(
              'district_id, reference_year, stage_of_extraction_pct, category, source',
            )
            .order('reference_year', ascending: false)
            .limit(2000),
        _client
            .from('rainfall_observed')
            .select(
              'district_id, quarter_start, reported_mm, reporting_days, quarter_days',
            )
            .order('quarter_start', ascending: false)
            .limit(5000),
      ],
    ];

    final results = await Future.wait<dynamic>(futures);

    final districts = results[0] as List<District>;
    final historyRows = results[1] as List<dynamic>;
    final forecastRows = results[2] as List<dynamic>;
    final resourceRows =
        !isDemoMode ? results[3] as List<dynamic> : const <dynamic>[];
    final rainfallRows =
        !isDemoMode ? results[4] as List<dynamic> : const <dynamic>[];

    final latestHistoryByDistrict = <String, WaterHistory>{};
    for (final raw in historyRows) {
      final item = WaterHistory.fromJson(Map<String, dynamic>.from(raw as Map));
      if (item.isDemo != isDemoMode) continue;
      final existing = latestHistoryByDistrict[item.districtId];
      if (existing == null) {
        latestHistoryByDistrict[item.districtId] = item;
      } else if (existing.depthMBgl == null && item.depthMBgl != null) {
        latestHistoryByDistrict[item.districtId] = item;
      }
    }

    final latestForecastByDistrict = <String, Forecast>{};
    for (final raw in forecastRows) {
      final item = Forecast.fromJson(Map<String, dynamic>.from(raw as Map));
      if (item.isDemo == isDemoMode) {
        latestForecastByDistrict.putIfAbsent(item.districtId, () => item);
      }
    }

    final latestResourceByDistrict = <String, AnnualResource>{};
    for (final raw in resourceRows) {
      final item =
          AnnualResource.fromJson(Map<String, dynamic>.from(raw as Map));
      latestResourceByDistrict.putIfAbsent(item.districtId, () => item);
    }

    final latestRainfallByDistrict = <String, RainfallObserved>{};
    for (final raw in rainfallRows) {
      final item =
          RainfallObserved.fromJson(Map<String, dynamic>.from(raw as Map));
      final existing = latestRainfallByDistrict[item.districtId];
      if (existing == null) {
        latestRainfallByDistrict[item.districtId] = item;
      } else if (existing.reportedMm == null && item.reportedMm != null) {
        latestRainfallByDistrict[item.districtId] = item;
      }
    }

    final assessments = districts
        .map(
          (district) => RegionalRisk(
            district: district,
            latestHistory: latestHistoryByDistrict[district.districtId],
            latestRainfall: latestRainfallByDistrict[district.districtId],
            annualResource: latestResourceByDistrict[district.districtId],
            latestForecast: latestForecastByDistrict[district.districtId],
          ),
        )
        .toList();

    assessments.sort((a, b) {
      final aStage = a.stageOfExtractionPct;
      final bStage = b.stageOfExtractionPct;
      if (aStage != null && bStage != null) {
        final cmp = bStage.compareTo(aStage);
        if (cmp != 0) return cmp;
      } else if (aStage != null) {
        return -1;
      } else if (bStage != null) {
        return 1;
      }
      return a.district.name
          .toLowerCase()
          .compareTo(b.district.name.toLowerCase());
    });

    return assessments;
  }

  static int _compareDates(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }
}
