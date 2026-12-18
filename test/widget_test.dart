import 'package:aquavision/aquasense_dashboard.dart';
import 'package:aquavision/models/district_model.dart';
import 'package:aquavision/models/forecast_model.dart';
import 'package:aquavision/models/water_history_model.dart';
import 'package:aquavision/repositories/groundwater_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGroundwaterRepository extends GroundwaterRepository {
  _FakeGroundwaterRepository({this.shouldThrow = false}) : super(isDemoMode: true);

  final bool shouldThrow;

  static const _pune = District(
    districtId: 'dist_pune',
    name: 'Pune',
    state: 'Maharashtra',
    latitude: 18.52,
    longitude: 73.85,
  );

  static const _baramati = District(
    districtId: 'dist_baramati',
    name: 'Baramati',
    state: 'Maharashtra',
    latitude: 18.15,
    longitude: 74.58,
  );

  @override
  Future<List<District>> getDistricts() async {
    if (shouldThrow) throw Exception('Network error');
    return const [_pune, _baramati];
  }

  @override
  Future<List<WaterHistory>> getWaterHistory(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (districtId == 'dist_pune') {
      return [
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2024, 4, 1),
          depthMBgl: 11.4,
          wellCount: 42,
          rainfallMm: 310,
          consumptionMld: 1180,
          source: 'GSDA',
          isDemo: true,
        ),
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2024, 10, 1),
          depthMBgl: 12.4,
          wellCount: 45,
          rainfallMm: 742,
          consumptionMld: 1240,
          source: 'GSDA',
          isDemo: true,
        ),
      ];
    }
    return [
      WaterHistory(
        districtId: districtId,
        quarterStart: DateTime(2024, 10, 1),
        depthMBgl: 15.8,
        wellCount: 18,
        rainfallMm: 514,
        consumptionMld: null,
        source: 'GSDA',
        isDemo: true,
      ),
    ];
  }

  @override
  Future<Forecast?> getLatestForecast(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (districtId == 'dist_pune') {
      return Forecast(
        districtId: districtId,
        asOf: DateTime(2024, 12, 1),
        targetQuarter: DateTime(2025, 1, 1),
        predictedDepthMBgl: 13.2,
        riskScore: 76,
        riskLevel: 'high',
        modelVersion: 'v1.0-demo',
        recommendation: 'Desilt recharge pits before summer.',
        isDemo: true,
      );
    }
    return null;
  }

  @override
  Future<List<Forecast>> getForecastHistory(String districtId) async {
    final latest = await getLatestForecast(districtId);
    return latest == null ? const [] : [latest];
  }

  @override
  Future<List<RegionalRisk>> getRegionalRisks() async {
    if (shouldThrow) throw Exception('Network error');
    final puneHistory = await getWaterHistory('dist_pune');
    final puneForecast = await getLatestForecast('dist_pune');
    final baramatiHistory = await getWaterHistory('dist_baramati');
    return [
      RegionalRisk(
        district: _pune,
        latestHistory: puneHistory.last,
        latestForecast: puneForecast,
      ),
      RegionalRisk(
        district: _baramati,
        latestHistory: baramatiHistory.first,
        latestForecast: null,
      ),
    ];
  }
}

void main() {
  test('Models safely parse nullable fields and numeric types', () {
    final district = District.fromJson({
      'district_id': 'd1',
      'name': 'Nashik',
      'state': null,
      'latitude': '19.9975',
      'longitude': 73.7898,
    });
    expect(district.districtId, 'd1');
    expect(district.name, 'Nashik');
    expect(district.state, isNull);
    expect(district.latitude, closeTo(19.9975, 0.0001));
    expect(district.longitude, closeTo(73.7898, 0.0001));

    final history = WaterHistory.fromJson({
      'district_id': 'd1',
      'quarter_start': '2024-07-01',
      'depth_m_bgl': 10,
      'well_count': '25',
      'rainfall_mm': null,
      'consumption_mld': '870.5',
      'is_demo': true,
    });
    expect(history.quarterLabel(), 'Q3 2024');
    expect(history.depthMBgl, 10.0);
    expect(history.wellCount, 25);
    expect(history.rainfallMm, isNull);
    expect(history.consumptionMld, 870.5);
    expect(history.isDemo, isTrue);

    final forecast = Forecast.fromJson({
      'district_id': 'd1',
      'as_of': '2024-10-01',
      'target_quarter': '2025-01-01',
      'predicted_depth_m_bgl': '11.3',
      'risk_score': 64.0,
      'risk_level': 'Moderate',
      'is_demo': true,
    });
    expect(forecast.targetQuarterLabel(), 'Q1 2025');
    expect(forecast.riskScore, 64);
    expect(forecast.riskCategory, RiskCategory.moderate);
  });

  testWidgets('AquaSenseDashboard loads dynamic districts and updates on change',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Demo Data'), findsOneWidget);
    expect(find.text('12.4 m'), findsOneWidget);
    expect(find.text('742 mm'), findsOneWidget);
    expect(find.text('1,240 ML/day'), findsOneWidget);
    expect(find.text('High'), findsAtLeastNWidgets(1));
    expect(find.text('Desilt recharge pits before summer.'), findsAtLeastNWidgets(1));

    // Switch district to Baramati (missing forecast and consumption, single history point)
    await tester.tap(find.byType(DropdownButtonFormField<District>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Baramati, Maharashtra').last);
    await tester.pumpAndSettle();

    expect(find.text('15.8 m'), findsOneWidget);
    expect(find.text('514 mm'), findsOneWidget);
    // Missing consumption, depletion rate (only 1 data point), and forecast recommendation
    expect(find.text('Data unavailable'), findsAtLeastNWidgets(2));
    expect(find.text('Unknown'), findsAtLeastNWidgets(1));
  });

  testWidgets('AquaSenseDashboard shows error and retry button on failure',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(shouldThrow: true),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Failed to Load Data'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });
}
