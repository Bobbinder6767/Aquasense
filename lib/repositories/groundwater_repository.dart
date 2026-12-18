import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/config/env.dart';
import '../models/district_model.dart';
import '../models/forecast_model.dart';
import '../models/water_history_model.dart';
import '../services/supabase_service.dart';

/// Combined district, latest observation, and latest forecast for regional summaries.
class RegionalRisk {
  final District district;
  final WaterHistory? latestHistory;
  final Forecast? latestForecast;

  const RegionalRisk({
    required this.district,
    this.latestHistory,
    this.latestForecast,
  });

  RiskCategory get riskCategory =>
      latestForecast?.riskCategory ?? RiskCategory.unknown;
}

/// Repository for querying groundwater, climate, and forecast data from Supabase.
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

  /// Fetches all districts ordered alphabetically by name.
  Future<List<District>> getDistricts() async {
    final rows = await _client
        .from('districts')
        .select('district_id, name, state, latitude, longitude')
        .order('name', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => District.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  /// Fetches quarterly historical records for [districtId], sorted chronologically.
  Future<List<WaterHistory>> getWaterHistory(String districtId) async {
    final rows = await _client
        .from('water_history')
        .select(
          'district_id, quarter_start, depth_m_bgl, well_count, '
          'rainfall_mm, consumption_mld, source, is_demo',
        )
        .eq('district_id', districtId)
        .eq('is_demo', isDemoMode)
        .order('quarter_start', ascending: true);

    final history = (rows as List<dynamic>)
        .map((row) =>
            WaterHistory.fromJson(Map<String, dynamic>.from(row as Map)))
        .where((item) => item.isDemo == isDemoMode)
        .toList();

    history.sort((a, b) {
      final ad = a.quarterStart;
      final bd = b.quarterStart;
      if (ad == null && bd == null) return 0;
      if (ad == null) return 1;
      if (bd == null) return -1;
      return ad.compareTo(bd);
    });

    return history;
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
      final at = a.targetQuarter;
      final bt = b.targetQuarter;
      if (at == null && bt == null) return 0;
      if (at == null) return 1;
      if (bt == null) return -1;
      final quarterCmp = at.compareTo(bt);
      if (quarterCmp != 0) return quarterCmp;
      final aa = a.asOf;
      final ba = b.asOf;
      if (aa == null || ba == null) return 0;
      return aa.compareTo(ba);
    });

    return forecasts;
  }

  /// Fetches all districts paired with their latest water history and forecast.
  Future<List<RegionalRisk>> getRegionalRisks() async {
    final results = await Future.wait<dynamic>([
      getDistricts(),
      _client
          .from('water_history')
          .select(
            'district_id, quarter_start, depth_m_bgl, well_count, '
            'rainfall_mm, consumption_mld, source, is_demo',
          )
          .eq('is_demo', isDemoMode)
          .order('quarter_start', ascending: false),
      _client
          .from('forecasts')
          .select(
            'district_id, as_of, target_quarter, predicted_depth_m_bgl, '
            'risk_score, risk_level, model_version, recommendation, is_demo',
          )
          .eq('is_demo', isDemoMode)
          .order('as_of', ascending: false)
          .order('target_quarter', ascending: false),
    ]);

    final districts = results[0] as List<District>;
    final historyRows = results[1] as List<dynamic>;
    final forecastRows = results[2] as List<dynamic>;

    final latestHistoryByDistrict = <String, WaterHistory>{};
    for (final raw in historyRows) {
      final item = WaterHistory.fromJson(Map<String, dynamic>.from(raw as Map));
      if (item.isDemo == isDemoMode) {
        latestHistoryByDistrict.putIfAbsent(item.districtId, () => item);
      }
    }

    final latestForecastByDistrict = <String, Forecast>{};
    for (final raw in forecastRows) {
      final item = Forecast.fromJson(Map<String, dynamic>.from(raw as Map));
      if (item.isDemo == isDemoMode) {
        latestForecastByDistrict.putIfAbsent(item.districtId, () => item);
      }
    }

    return districts
        .map(
          (district) => RegionalRisk(
            district: district,
            latestHistory: latestHistoryByDistrict[district.districtId],
            latestForecast: latestForecastByDistrict[district.districtId],
          ),
        )
        .toList();
  }
}
