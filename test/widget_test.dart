import 'package:aquavision/aquasense_dashboard.dart';
import 'package:aquavision/core/config/env.dart';
import 'package:aquavision/models/annual_resource_model.dart';
import 'package:aquavision/models/district_model.dart';
import 'package:aquavision/models/forecast_model.dart';
import 'package:aquavision/models/rainfall_observed_model.dart';
import 'package:aquavision/models/water_history_model.dart';
import 'package:aquavision/repositories/groundwater_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGroundwaterRepository extends GroundwaterRepository {
  _FakeGroundwaterRepository({
    this.shouldThrow = false,
    super.isDemoMode = false,
  });

  final bool shouldThrow;

  static const _ahmednagar = District(
    districtId: 'dist_ahmednagar',
    name: 'Ahmednagar',
    state: 'Maharashtra',
    latitude: 19.09,
    longitude: 74.74,
  );

  static const _pune = District(
    districtId: 'dist_pune',
    name: 'Pune',
    state: 'Maharashtra',
    latitude: 18.52,
    longitude: 73.85,
  );

  static const _satara = District(
    districtId: 'dist_satara',
    name: 'Satara',
    state: 'Maharashtra',
    latitude: 17.68,
    longitude: 74.01,
  );

  static const _solapur = District(
    districtId: 'dist_solapur',
    name: 'Solapur',
    state: 'Maharashtra',
    latitude: 17.66,
    longitude: 75.91,
  );

  static const _nagpur = District(
    districtId: 'dist_nagpur',
    name: 'Nagpur',
    state: 'Maharashtra',
    latitude: 21.14,
    longitude: 79.08,
  );

  static const _thane = District(
    districtId: 'dist_thane',
    name: 'Thane',
    state: 'Maharashtra',
    latitude: 19.21,
    longitude: 72.97,
  );

  static const _allDistricts = [
    _ahmednagar,
    _nagpur,
    _pune,
    _satara,
    _solapur,
    _thane,
  ];

  @override
  GroundwaterRepository copyWithMode(bool demoMode) =>
      _FakeGroundwaterRepository(shouldThrow: shouldThrow, isDemoMode: demoMode);

  @override
  Future<List<District>> getDistricts() async {
    if (shouldThrow) throw Exception('Network error');
    return _allDistricts;
  }

  @override
  Future<List<WaterHistory>> getWaterHistory(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (isDemoMode) {
      return [
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2024, 10, 1),
          depthMBgl: 12.4,
          wellCount: 45,
          rainfallMm: 742,
          consumptionMld: 1240,
          source: 'Demo',
          isDemo: true,
        ),
      ];
    }

    if (districtId == 'dist_pune') {
      return [
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2022, 10, 1),
          depthMBgl: 5.5,
          wellCount: 38,
          source: 'CGWB',
          isDemo: false,
        ),
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2023, 4, 1),
          depthMBgl: 6.03,
          wellCount: 40,
          source: 'CGWB',
          isDemo: false,
        ),
      ];
    }

    if (districtId == 'dist_ahmednagar') {
      return [
        WaterHistory(
          districtId: districtId,
          quarterStart: DateTime(2023, 4, 1),
          depthMBgl: 11.2,
          wellCount: 22,
          source: 'CGWB',
          isDemo: false,
        ),
      ];
    }

    return const [];
  }

  @override
  Future<List<RainfallObserved>> getRainfallObserved(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (isDemoMode) return const [];
    if (districtId == 'dist_pune') {
      return [
        RainfallObserved(
          districtId: districtId,
          quarterStart: DateTime(2023, 1, 1),
          reportedMm: 12.4,
          reportingDays: 90,
          quarterDays: 90,
        ),
        RainfallObserved(
          districtId: districtId,
          quarterStart: DateTime(2023, 4, 1),
          reportedMm: 739.8,
          reportingDays: 19,
          quarterDays: 91,
        ),
      ];
    }
    return const [];
  }

  @override
  Future<AnnualResource?> getLatestAnnualResource(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (isDemoMode) return null;
    switch (districtId) {
      case 'dist_pune':
        return const AnnualResource(
          districtId: 'dist_pune',
          referenceYear: 2025,
          stageOfExtractionPct: 63.23,
          category: 'safe',
          source: 'CGWB',
        );
      case 'dist_ahmednagar':
        return const AnnualResource(
          districtId: 'dist_ahmednagar',
          referenceYear: 2025,
          stageOfExtractionPct: 104.5,
          category: 'over_exploited',
          source: 'CGWB',
        );
      case 'dist_solapur':
        return const AnnualResource(
          districtId: 'dist_solapur',
          referenceYear: 2025,
          stageOfExtractionPct: 92.1,
          category: 'critical',
          source: 'CGWB',
        );
      case 'dist_satara':
        return const AnnualResource(
          districtId: 'dist_satara',
          referenceYear: 2025,
          stageOfExtractionPct: 74.0,
          category: 'semi_critical',
          source: 'CGWB',
        );
      case 'dist_nagpur':
        return const AnnualResource(
          districtId: 'dist_nagpur',
          referenceYear: 2025,
          stageOfExtractionPct: 48.2,
          category: 'safe',
          source: 'CGWB',
        );
      default:
        return null;
    }
  }

  @override
  Future<Forecast?> getLatestForecast(String districtId) async {
    if (shouldThrow) throw Exception('Network error');
    if (isDemoMode && districtId == 'dist_pune') {
      return Forecast(
        districtId: districtId,
        asOf: DateTime(2024, 12, 1),
        targetQuarter: DateTime(2025, 1, 1),
        predictedDepthMBgl: 13.2,
        riskScore: 76,
        riskLevel: 'high',
        modelVersion: 'v1.0-demo',
        recommendation: 'Demo recommendation.',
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
    final items = <RegionalRisk>[];
    for (final d in _allDistricts) {
      final hist = await getWaterHistory(d.districtId);
      final rain = await getRainfallObserved(d.districtId);
      final res = await getLatestAnnualResource(d.districtId);
      final fc = await getLatestForecast(d.districtId);
      items.add(
        RegionalRisk(
          district: d,
          latestHistory: hist.isNotEmpty ? hist.last : null,
          latestRainfall: rain.isNotEmpty ? rain.last : null,
          annualResource: res,
          latestForecast: fc,
        ),
      );
    }
    items.sort((a, b) {
      final aStage = a.stageOfExtractionPct;
      final bStage = b.stageOfExtractionPct;
      if (aStage != null && bStage != null) return bStage.compareTo(aStage);
      if (aStage != null) return -1;
      if (bStage != null) return 1;
      return a.district.name.compareTo(b.district.name);
    });
    return items;
  }
}

class _LiveMaharashtraRepository extends GroundwaterRepository {
  _LiveMaharashtraRepository() : super();

  static const _gadchiroli = District(
    districtId: 'mh-gadchiroli',
    name: 'Gadchiroli',
    state: 'Maharashtra',
    latitude: 20.18,
    longitude: 80.0,
  );

  static const _pune = District(
    districtId: 'mh-pune',
    name: 'Pune',
    state: 'Maharashtra',
    latitude: 18.52,
    longitude: 73.85,
  );

  static List<WaterHistory> _buildNineNonDemoRecords({
    required String districtId,
    required double startDepth,
    required double depthStep,
    required double startRain,
  }) {
    final quarters = [
      DateTime(2021, 1, 1),
      DateTime(2021, 7, 1),
      DateTime(2021, 10, 1),
      DateTime(2022, 1, 1),
      DateTime(2022, 4, 1),
      DateTime(2022, 7, 1),
      DateTime(2022, 10, 1),
      DateTime(2023, 1, 1),
      DateTime(2023, 4, 1),
    ];
    return [
      for (int i = 0; i < quarters.length; i++)
        WaterHistory.fromJson({
          'district_id': districtId,
          'quarter_start': quarters[i].toIso8601String().split('T').first,
          'depth_m_bgl': startDepth + (i * depthStep),
          'well_count': 20 + i,
          'rainfall_mm': startRain + (i * 25),
          'consumption_mld': null,
          'source': 'CGWB',
          'is_demo': false,
        }),
    ];
  }

  final List<WaterHistory> _allHistory = [
    ..._buildNineNonDemoRecords(
      districtId: 'mh-pune',
      startDepth: 6.0,
      depthStep: 0.25,
      startRain: 100,
    ),
    ..._buildNineNonDemoRecords(
      districtId: 'mh-gadchiroli',
      startDepth: 3.2,
      depthStep: 0.2,
      startRain: 250,
    ),
  ];

  @override
  Future<List<District>> getDistricts() async => const [_gadchiroli, _pune];

  @override
  Future<List<WaterHistory>> getWaterHistory(String districtId) async {
    return _allHistory
        .where((h) => h.districtId == districtId && h.isDemo == isDemoMode)
        .toList();
  }

  @override
  Future<Forecast?> getLatestForecast(String districtId) async => null;

  @override
  Future<List<Forecast>> getForecastHistory(String districtId) async =>
      const [];

  @override
  Future<List<RegionalRisk>> getRegionalRisks() async {
    final puneHist = await getWaterHistory('mh-pune');
    final gadHist = await getWaterHistory('mh-gadchiroli');
    return [
      RegionalRisk(
        district: _gadchiroli,
        latestHistory: gadHist.isNotEmpty ? gadHist.last : null,
      ),
      RegionalRisk(
        district: _pune,
        latestHistory: puneHist.isNotEmpty ? puneHist.last : null,
      ),
    ];
  }
}

void main() {
  test('EnvConfig defaults to real data mode (isDemoMode = false)', () {
    expect(EnvConfig.isDemoMode, isFalse);
  });

  test('Models safely parse nullable fields, rainfall coverage, and resources',
      () {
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
      'quarter_start': '2023-04-01',
      'depth_m_bgl': 6.03,
      'well_count': '40',
      'rainfall_mm': null,
      'rainfall_days': 19,
      'quarter_days': 91,
      'consumption_mld': null,
      'is_demo': false,
    });
    expect(history.quarterLabel(), 'Q2 2023');
    expect(history.depthMBgl, closeTo(6.03, 0.001));
    expect(history.wellCount, 40);
    expect(history.rainfallMm, isNull);
    expect(history.rainfallDays, 19);
    expect(history.quarterDays, 91);
    expect(history.isDemo, isFalse);

    final rainfall = RainfallObserved.fromJson({
      'district_id': 'd1',
      'quarter_start': '2023-04-01',
      'reported_mm': '739.8',
      'reporting_days': 19,
      'quarter_days': 91,
    });
    expect(rainfall.quarterLabel(), 'Q2 2023');
    expect(rainfall.reportedMm, closeTo(739.8, 0.001));
    expect(rainfall.hasIncompleteCoverage, isTrue);
    expect(rainfall.coverageLabel, '19 of 91 days reported');

    final resource = AnnualResource.fromJson({
      'district_id': 'd1',
      'reference_year': 2025,
      'stage_of_extraction_pct': 63.23,
      'category': 'semi_critical',
      'source': 'CGWB',
    });
    expect(resource.referenceYear, 2025);
    expect(resource.stageOfExtractionPct, closeTo(63.23, 0.001));
    expect(resource.extractionCategory, ExtractionCategory.semiCritical);
    expect(resource.displayCategory, 'Semi-Critical');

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

  testWidgets(
      'AquaSenseDashboard defaults to Pune in Historical Data mode and renders KPIs, assessment, and searchable selector',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Historical Data'), findsOneWidget);
    expect(find.text('Live Data'), findsNothing);
    expect(find.text('Pune, Maharashtra'), findsAtLeastNWidgets(1));
    expect(find.text('6.03 m'), findsOneWidget);
    expect(find.text('739.8 mm'), findsOneWidget);
    expect(find.text('63.23%'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.textContaining('19/91 days'), findsOneWidget);
    expect(find.text('Groundwater Extraction Assessment'), findsOneWidget);
    expect(find.text('Regional Groundwater Assessment'), findsOneWidget);
    expect(find.text('Rule-based recommendations'), findsOneWidget);

    // Regional top 5 only (Thane has null extraction so should be 6th and omitted from top 5)
    expect(find.text('Ahmednagar, Maharashtra'), findsOneWidget);
    expect(find.text('Thane, Maharashtra'), findsNothing);

    // Open Predictions tab -> displays Forecast pending when no non-demo forecast exists
    await tester.tap(find.text('Predictions'));
    await tester.pumpAndSettle();
    expect(find.text('Forecast pending'), findsAtLeastNWidgets(1));

    // Switch back to Home and search for Thane (missing observations & resource)
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('district_selector_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('district_search_field')),
      'Thane',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thane, Maharashtra').last);
    await tester.pumpAndSettle();

    expect(find.text('Thane, Maharashtra'), findsAtLeastNWidgets(1));
    expect(find.text('Data unavailable'), findsAtLeastNWidgets(4));
  });

  testWidgets('AquaSenseDashboard See All regional screen lists all districts',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('See all'));
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();

    expect(find.text('Regional Groundwater Assessment'), findsOneWidget);
    expect(find.text('6 districts'), findsOneWidget);
    expect(find.text('Ahmednagar, Maharashtra'), findsOneWidget);

    await tester.tap(find.text('Ahmednagar, Maharashtra'));
    await tester.pumpAndSettle();

    expect(find.text('11.20 m'), findsOneWidget);
    expect(find.text('104.50%'), findsOneWidget);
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

  testWidgets(
      'AquaSenseDashboard shows rainfall coverage details and supports demo mode fallback in Settings',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Open rainfall coverage details
    await tester.ensureVisible(find.text('View coverage details'));
    await tester.tap(find.text('View coverage details'));
    await tester.pumpAndSettle();

    expect(find.text('Observed Rainfall Coverage'), findsOneWidget);
    expect(find.text('19 of 91 days reported'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Open More -> Settings -> toggle Demonstration Mode fallback
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Demonstration Mode (Fallback)'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    expect(find.text('Demo Data'), findsOneWidget);
    expect(
      find.text('Demonstration mode: showing demo records only (is_demo = true).'),
      findsOneWidget,
    );
  });
}
