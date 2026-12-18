import 'dart:async';
import 'dart:convert';

import 'package:aquavision/aquasense_dashboard.dart';
import 'package:aquavision/core/config/env.dart';
import 'package:aquavision/main.dart';
import 'package:aquavision/models/annual_resource_model.dart';
import 'package:aquavision/models/district_model.dart';
import 'package:aquavision/models/forecast_model.dart';
import 'package:aquavision/models/rainfall_observed_model.dart';
import 'package:aquavision/models/water_history_model.dart';
import 'package:aquavision/repositories/groundwater_repository.dart';
import 'package:aquavision/screens/create_account_screen.dart';
import 'package:aquavision/screens/onboarding_screen.dart';
import 'package:aquavision/screens/sign_in_screen.dart';
import 'package:aquavision/services/auth_service.dart';
import 'package:aquavision/services/onboarding_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService({
    User? initialUser,
    this.signInError,
    this.signInEmailNotConfirmed = false,
    this.signUpError,
    this.resendError,
    this.requireEmailVerification = true,
    this.signInCompleter,
    this.googleSignInError,
    this.googleSignInCanceled = false,
    this.googleSignInCompleter,
    this.googleUser,
  }) : _currentUser = initialUser {
    if (initialUser != null) {
      _currentSession = Session(
        accessToken: 'test-token',
        tokenType: 'bearer',
        user: initialUser,
      );
    }
  }

  User? _currentUser;
  Session? _currentSession;
  final String? signInError;
  final bool signInEmailNotConfirmed;
  final String? signUpError;
  final String? resendError;
  final bool requireEmailVerification;
  final Completer<void>? signInCompleter;
  final String? googleSignInError;
  final bool googleSignInCanceled;
  final Completer<void>? googleSignInCompleter;
  final User? googleUser;
  bool signOutCalled = false;
  int googleSignInCalls = 0;
  final List<String> resendVerificationEmails = [];

  final StreamController<AuthState> _controller =
      StreamController<AuthState>.broadcast();

  @override
  bool get isGoogleOAuthConfigured => true;

  void emitExternalSignedIn(User user) {
    final session = Session(
      accessToken: 'external-token',
      tokenType: 'bearer',
      user: user,
    );
    _currentUser = user;
    _currentSession = session;
    _controller.add(AuthState(AuthChangeEvent.signedIn, session));
  }

  void emitAuthError(Object error) {
    _controller.addError(error);
  }

  @override
  User? get currentUser => _currentUser;

  @override
  Session? get currentSession => _currentSession;

  @override
  Stream<AuthState> get onAuthStateChange => _controller.stream;

  @override
  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (signInCompleter != null) {
      await signInCompleter!.future;
    }
    if (signInError != null) {
      throw AuthActionException(
        signInError!,
        isEmailNotConfirmed: signInEmailNotConfirmed,
      );
    }
    final user = User(
      id: 'user-1',
      appMetadata: const {},
      userMetadata: const {'full_name': 'Rahul Kulkarni'},
      aud: 'authenticated',
      email: email.trim(),
      createdAt: '2026-01-01T00:00:00Z',
    );
    final session = Session(
      accessToken: 'token-1',
      tokenType: 'bearer',
      user: user,
    );
    _currentUser = user;
    _currentSession = session;
    _controller.add(AuthState(AuthChangeEvent.signedIn, session));
    return AuthResponse(session: session, user: user);
  }

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String fullName,
    required String email,
    required String password,
    required String state,
    required String district,
    String? villageOrCity,
  }) async {
    if (signUpError != null) {
      throw AuthActionException(signUpError!);
    }
    final user = User(
      id: 'user-2',
      appMetadata: const {},
      userMetadata: {
        'full_name': fullName.trim(),
        'state': state,
        'district': district,
      },
      aud: 'authenticated',
      email: email.trim(),
      createdAt: '2026-01-01T00:00:00Z',
    );
    if (requireEmailVerification) {
      return SignUpOutcome(
        email: email.trim(),
        requiresEmailVerification: true,
        user: user,
        session: null,
      );
    }
    final session = Session(
      accessToken: 'token-2',
      tokenType: 'bearer',
      user: user,
    );
    _currentUser = user;
    _currentSession = session;
    _controller.add(AuthState(AuthChangeEvent.signedIn, session));
    return SignUpOutcome(
      email: email.trim(),
      requiresEmailVerification: false,
      user: user,
      session: session,
    );
  }

  @override
  Future<void> resendSignupVerification(String email) async {
    if (resendError != null) {
      throw AuthActionException(resendError!);
    }
    resendVerificationEmails.add(email.trim());
  }

  @override
  Future<AuthResponse?> signInWithGoogle() async {
    googleSignInCalls++;
    if (googleSignInCompleter != null) {
      await googleSignInCompleter!.future;
    }
    if (googleSignInCanceled) {
      return null;
    }
    if (googleSignInError != null) {
      throw AuthActionException(googleSignInError!);
    }
    final user =
        googleUser ??
        const User(
          id: 'google-user-1',
          appMetadata: {'provider': 'google'},
          userMetadata: {'full_name': 'Asha Patil'},
          aud: 'authenticated',
          email: 'asha.patil@example.com',
          createdAt: '2026-01-01T00:00:00Z',
        );
    final session = Session(
      accessToken: 'google-session-token',
      tokenType: 'bearer',
      user: user,
    );
    _currentUser = user;
    _currentSession = session;
    _controller.add(AuthState(AuthChangeEvent.signedIn, session));
    return AuthResponse(session: session, user: user);
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
    _currentUser = null;
    _currentSession = null;
    _controller.add(const AuthState(AuthChangeEvent.signedOut, null));
  }
}

class _FakeGroundwaterRepository extends GroundwaterRepository {
  _FakeGroundwaterRepository({
    this.shouldThrow = false,
    this.districtsOverride,
    this.onGetDistricts,
    super.isDemoMode = false,
  });

  final bool shouldThrow;
  final List<District>? districtsOverride;
  final Future<List<District>> Function()? onGetDistricts;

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
    if (onGetDistricts != null) {
      return onGetDistricts!();
    }
    if (shouldThrow) throw Exception('Network error');
    return districtsOverride ?? _allDistricts;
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
    await tester.ensureVisible(find.text('Settings'));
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

  testWidgets(
      'AquaSenseDashboard removes Monitor tab and keeps Home, Predictions, Map, More navigation working',
      (WidgetTester tester) async {
    String? mappedDistrict;
    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          onMap: (district) => mappedDistrict = district,
        ),
      ),
    );

    await tester.pumpAndSettle();

    final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = navBar.destinations
        .cast<NavigationDestination>()
        .map((d) => d.label)
        .toList();
    expect(labels, ['Home', 'Predictions', 'Map', 'More']);
    expect(find.text('Monitor'), findsNothing);

    // Tapping More shows More Modules, and Rainfall Analysis routes back to Home.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('More Modules'), findsOneWidget);

    await tester.tap(find.text('Rainfall Analysis'));
    await tester.pumpAndSettle();
    expect(find.text('Groundwater Extraction Assessment'), findsOneWidget);
    expect(find.text('Forecast pending'), findsNothing);

    // Tapping Predictions opens Predictions tab (index 1).
    await tester.tap(find.text('Predictions'));
    await tester.pumpAndSettle();
    expect(find.text('Groundwater Level Forecast'), findsOneWidget);
    expect(find.text('Forecast pending'), findsAtLeastNWidgets(1));

    // Tapping Map in the bottom NavigationBar triggers onMap at index 2.
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Map'),
      ),
    );
    await tester.pumpAndSettle();
    expect(mappedDistrict, 'Pune');

    // Tapping the Map shortcut inside Conservation Actions also uses index 2.
    mappedDistrict = null;
    await tester.ensureVisible(find.widgetWithText(TextButton, 'Map'));
    await tester.tap(find.widgetWithText(TextButton, 'Map'));
    await tester.pumpAndSettle();
    expect(mappedDistrict, 'Pune');
  });

  test('OnboardingService persists completion state in SharedPreferences',
      () async {
    SharedPreferences.setMockInitialValues({});
    expect(await OnboardingService.isCompleted(), isFalse);

    await OnboardingService.markCompleted();
    expect(await OnboardingService.isCompleted(), isTrue);
  });

  testWidgets(
      'First launch shows Onboarding, persists completion, and subsequent launch skips to dashboard',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: false,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(
      find.text('Understand Groundwater. Predict Tomorrow.'),
      findsOneWidget,
    );
    expect(find.text('Monitor'), findsOneWidget);
    expect(find.text('Predict'), findsOneWidget);
    expect(find.text('Conserve'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    await tester.ensureVisible(find.text('Get Started'));
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(await OnboardingService.isCompleted(), isTrue);
    expect(find.byType(CreateAccountScreen), findsOneWidget);

    // Guest access leads directly to the dashboard without mandatory login.
    await tester.ensureVisible(
      find.byKey(const Key('signup_continue_guest_button')),
    );
    await tester.tap(find.byKey(const Key('signup_continue_guest_button')));
    await tester.pumpAndSettle();

    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('Historical Data'), findsOneWidget);

    // Returning user launch skips Onboarding directly to the dashboard.
    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: true,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
  });

  testWidgets(
      'SignInScreen renders Stitch controls, toggles password, validates, and links to CreateAccountScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SignInScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome Back'), findsOneWidget);
    expect(find.text('Community Access'), findsOneWidget);
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    final passwordEditable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('signin_password_field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(passwordEditable.obscureText, isTrue);

    await tester.tap(find.byKey(const Key('signin_password_toggle')));
    await tester.pump();
    final visibleEditable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('signin_password_field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(visibleEditable.obscureText, isFalse);

    // Empty submit shows validation errors.
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your email address.'), findsOneWidget);
    expect(find.text('Please enter your password.'), findsOneWidget);

    // Valid submit with uninitialized AuthService shows honest unavailability error.
    await tester.enterText(
      find.byKey(const Key('signin_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signin_password_field')),
      'Secret123!',
    );
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Authentication service is unavailable'),
      findsOneWidget,
    );

    // Google OAuth button does not simulate login when unconfigured.
    await tester.ensureVisible(find.byKey(const Key('signin_google_button')));
    await tester.tap(find.byKey(const Key('signin_google_button')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Google Sign-In is not configured yet'),
      findsOneWidget,
    );

    // Navigate to Create Account screen.
    await tester.ensureVisible(find.byKey(const Key('signin_to_signup_link')));
    await tester.tap(find.byKey(const Key('signin_to_signup_link')));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsOneWidget);
  });

  testWidgets(
      'CreateAccountScreen removes State dropdown, loads districts dynamically, validates inputs, toggles password visibility, and links to SignInScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Create Your Account'), findsOneWidget);
    expect(find.byKey(const Key('signup_state_dropdown')), findsNothing);
    expect(find.text('State'), findsNothing);
    expect(find.text('Ahmednagar'), findsOneWidget);

    // Password & confirm password visibility toggles.
    await tester.tap(find.byKey(const Key('signup_password_toggle')));
    await tester.tap(find.byKey(const Key('signup_confirm_password_toggle')));
    await tester.pump();
    final passEditable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('signup_password_field')),
        matching: find.byType(EditableText),
      ),
    );
    final confirmEditable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('signup_confirm_password_field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(passEditable.obscureText, isFalse);
    expect(confirmEditable.obscureText, isFalse);

    // Submit empty form triggers field and terms validation.
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your full name.'), findsOneWidget);
    expect(
      find.text('Please agree to the Terms of Service and Privacy Policy.'),
      findsOneWidget,
    );

    // Mismatched passwords validation.
    await tester.enterText(
      find.byKey(const Key('signup_name_field')),
      'Rahul Kulkarni',
    );
    await tester.enterText(
      find.byKey(const Key('signup_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signup_password_field')),
      'StrongPass1',
    );
    await tester.enterText(
      find.byKey(const Key('signup_confirm_password_field')),
      'Different1',
    );
    await tester.ensureVisible(find.byKey(const Key('signup_terms_checkbox')));
    await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match.'), findsOneWidget);

    // Navigate back to Sign In screen.
    await tester.ensureVisible(find.byKey(const Key('signup_to_signin_link')));
    await tester.tap(find.byKey(const Key('signup_to_signin_link')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets(
      'Email login shows loading, handles auth errors, and navigates to dashboard on success',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final failingAuth = _FakeAuthService(
      signInError: 'Incorrect email or password. Please try again.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(authService: failingAuth),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signin_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signin_password_field')),
      'WrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Incorrect email or password. Please try again.'),
      findsOneWidget,
    );

    // Loading state and successful navigation to dashboard.
    final completer = Completer<void>();
    final successAuth = _FakeAuthService(signInCompleter: completer);
    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: true,
        authService: successAuth,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: successAuth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Profile -> Sign In.
    await tester.tap(find.byTooltip('Guest profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signin_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signin_password_field')),
      'CorrectPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pump();
    expect(find.text('Signing In...'), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
  });

  testWidgets(
      'CreateAccountScreen handles email verification outcome and errors via AuthService',
      (WidgetTester tester) async {
    final verifyAuth = _FakeAuthService(requireEmailVerification: true);
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          authService: verifyAuth,
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signup_name_field')),
      'Rahul Kulkarni',
    );
    await tester.enterText(
      find.byKey(const Key('signup_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signup_password_field')),
      'StrongPass1',
    );
    await tester.enterText(
      find.byKey(const Key('signup_confirm_password_field')),
      'StrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signup_terms_checkbox')));
    await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('verify your email address before signing in'),
      findsOneWidget,
    );

    final errorAuth = _FakeAuthService(
      signUpError:
          'An account with this email already exists. Please sign in instead.',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          key: const Key('signup_error_screen'),
          authService: errorAuth,
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signup_name_field')),
      'Rahul Kulkarni',
    );
    await tester.enterText(
      find.byKey(const Key('signup_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signup_password_field')),
      'StrongPass1',
    );
    await tester.enterText(
      find.byKey(const Key('signup_confirm_password_field')),
      'StrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signup_terms_checkbox')));
    await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'An account with this email already exists. Please sign in instead.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
      'Restored session displays user profile and Log Out returns to guest state',
      (WidgetTester tester) async {
    const restoredUser = User(
      id: 'user-restored',
      appMetadata: {},
      userMetadata: {'full_name': 'Rahul Kulkarni'},
      aud: 'authenticated',
      email: 'rahul@example.com',
      createdAt: '2026-01-01T00:00:00Z',
    );
    final authService = _FakeAuthService(initialUser: restoredUser);

    await tester.pumpWidget(
      MaterialApp(
        home: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Restored user initials appear in AppBar.
    expect(find.text('RK'), findsOneWidget);

    await tester.tap(find.byTooltip('Account profile'));
    await tester.pumpAndSettle();

    expect(find.text('Rahul Kulkarni'), findsOneWidget);
    expect(find.text('Signed In'), findsOneWidget);
    expect(find.byKey(const Key('profile_logout_button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile_logout_button')));
    await tester.pumpAndSettle();

    expect(authService.signOutCalled, isTrue);
    expect(find.text('GU'), findsOneWidget);
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
  });

  testWidgets(
      'CreateAccountScreen allows resending verification email and proceeding to SignInScreen',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final authService = _FakeAuthService(requireEmailVerification: true);

    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          authService: authService,
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signup_name_field')),
      'Rahul Kulkarni',
    );
    await tester.enterText(
      find.byKey(const Key('signup_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signup_password_field')),
      'StrongPass1',
    );
    await tester.enterText(
      find.byKey(const Key('signup_confirm_password_field')),
      'StrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signup_terms_checkbox')));
    await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('signup_resend_verification_button')),
      findsOneWidget,
    );
    await tester.ensureVisible(
      find.byKey(const Key('signup_resend_verification_button')),
    );
    await tester.tap(find.byKey(const Key('signup_resend_verification_button')));
    await tester.pumpAndSettle();

    expect(authService.resendVerificationEmails, ['rahul@example.com']);
    expect(
      find.textContaining('Verification email resent to rahul@example.com'),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const Key('signup_verified_signin_button')),
    );
    await tester.tap(find.byKey(const Key('signup_verified_signin_button')));
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsOneWidget);
    final emailField = tester.widget<TextFormField>(
      find.byKey(const Key('signin_email_field')),
    );
    expect(emailField.controller?.text, 'rahul@example.com');
  });

  testWidgets(
      'SignInScreen offers resend verification action when email is not confirmed',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final authService = _FakeAuthService(
      signInError:
          'Please verify your email address before signing in. Check your inbox for the verification link.',
      signInEmailNotConfirmed: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(authService: authService),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signin_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signin_password_field')),
      'StrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('signin_resend_verification_button')),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const Key('signin_resend_verification_button')),
    );
    await tester.tap(find.byKey(const Key('signin_resend_verification_button')));
    await tester.pumpAndSettle();

    expect(authService.resendVerificationEmails, ['rahul@example.com']);
    expect(
      find.textContaining('Verification email resent to rahul@example.com'),
      findsOneWidget,
    );

    final failingResendAuth = _FakeAuthService(
      signInError:
          'Please verify your email address before signing in. Check your inbox for the verification link.',
      signInEmailNotConfirmed: true,
      resendError: 'Too many attempts. Please wait a moment and try again.',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(
          key: const Key('signin_resend_error_screen'),
          authService: failingResendAuth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('signin_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signin_password_field')),
      'StrongPass1',
    );
    await tester.ensureVisible(find.byKey(const Key('signin_submit_button')));
    await tester.tap(find.byKey(const Key('signin_submit_button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('signin_resend_verification_button')),
    );
    await tester.tap(find.byKey(const Key('signin_resend_verification_button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Too many attempts. Please wait a moment and try again.'),
      findsOneWidget,
    );
  });

  testWidgets(
      'External AuthChangeEvent.signedIn pops auth screen back to dashboard',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final authService = _FakeAuthService();

    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: true,
        authService: authService,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Guest profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    const verifiedUser = User(
      id: 'user-verified',
      appMetadata: {},
      userMetadata: {'full_name': 'Rahul Kulkarni'},
      aud: 'authenticated',
      email: 'rahul@example.com',
      createdAt: '2026-01-01T00:00:00Z',
    );
    authService.emitExternalSignedIn(verifiedUser);
    await tester.pumpAndSettle();

    expect(find.byType(SignInScreen), findsNothing);
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
  });

  testWidgets(
      'CreateAccountScreen populates distinct Maharashtra districts dynamically and submits selected district',
      (WidgetTester tester) async {
    CreateAccountFormData? submitted;
    final repo = _FakeGroundwaterRepository(
      districtsOverride: const [
        District(districtId: 'd1', name: 'Pune', state: 'Maharashtra'),
        District(districtId: 'd2', name: 'pune', state: 'Maharashtra'),
        District(districtId: 'd3', name: 'Kolhapur', state: 'Maharashtra'),
        District(districtId: 'd4', name: 'Jaipur', state: 'Rajasthan'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          repository: repo,
          onCreateAccountSubmit: (data) => submitted = data,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('State'), findsNothing);
    // Alphabetically first Maharashtra district is selected by default.
    expect(find.text('Kolhapur'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('signup_name_field')),
      'Rahul Kulkarni',
    );
    await tester.enterText(
      find.byKey(const Key('signup_email_field')),
      'rahul@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('signup_password_field')),
      'StrongPass1',
    );
    await tester.enterText(
      find.byKey(const Key('signup_confirm_password_field')),
      'StrongPass1',
    );

    await tester.ensureVisible(find.text('Kolhapur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kolhapur'));
    await tester.pumpAndSettle();

    expect(find.text('Jaipur'), findsNothing);
    expect(find.text('Pune'), findsOneWidget);
    await tester.tap(find.text('Pune').last);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('signup_terms_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signup_terms_checkbox')));
    await tester.ensureVisible(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('signup_submit_button')));
    await tester.pumpAndSettle();

    expect(submitted, isNotNull);
    expect(submitted!.state, 'Maharashtra');
    expect(submitted!.district, 'Pune');
  });

  testWidgets(
      'CreateAccountScreen handles loading, empty, and error/retry states for Maharashtra districts',
      (WidgetTester tester) async {
    final loadingCompleter = Completer<List<District>>();
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          key: const Key('signup_loading_case'),
          repository: _FakeGroundwaterRepository(
            onGetDistricts: () => loadingCompleter.future,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.byKey(const Key('signup_district_loading_field')),
      findsOneWidget,
    );
    loadingCompleter.complete(const [
      District(districtId: 'd1', name: 'Satara', state: 'Maharashtra'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Satara'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          key: const Key('signup_empty_case'),
          repository: _FakeGroundwaterRepository(districtsOverride: const []),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('signup_district_empty_field')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('signup_districts_retry_button')),
      findsOneWidget,
    );

    bool shouldFail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          key: const Key('signup_error_retry_case'),
          repository: _FakeGroundwaterRepository(
            onGetDistricts: () async {
              if (shouldFail) throw Exception('Network error');
              return const [
                District(
                  districtId: 'd1',
                  name: 'Nashik',
                  state: 'Maharashtra',
                ),
              ];
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('signup_district_error_field')),
      findsOneWidget,
    );

    shouldFail = false;
    await tester.ensureVisible(
      find.byKey(const Key('signup_districts_retry_button')),
    );
    await tester.tap(find.byKey(const Key('signup_districts_retry_button')));
    await tester.pumpAndSettle();
    expect(find.text('Nashik'), findsOneWidget);
  });

  testWidgets(
      'Verified deep-link session opens dashboard even before onboarding completion and ignores duplicate events',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final authService = _FakeAuthService();

    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: false,
        authService: authService,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsOneWidget);

    const verifiedUser = User(
      id: 'user-verified-deeplink',
      appMetadata: {},
      userMetadata: {'full_name': 'Rahul Kulkarni'},
      aud: 'authenticated',
      email: 'rahul@example.com',
      createdAt: '2026-01-01T00:00:00Z',
    );

    authService.emitExternalSignedIn(verifiedUser);
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('RK'), findsOneWidget);
    expect(await OnboardingService.isCompleted(), isTrue);

    // A duplicate signedIn event must not create duplicate navigation.
    authService.emitExternalSignedIn(verifiedUser);
    await tester.pumpAndSettle();
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets(
      'Invalid or expired verification callback shows a friendly message without crashing',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final authService = _FakeAuthService();

    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: false,
        authService: authService,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: authService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    authService.emitAuthError(
      AuthException('Email link is invalid or has expired', code: 'otp_expired'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    expect(
      find.textContaining('verification link has expired'),
      findsOneWidget,
    );
  });

  test('AuthService maps callback errors to safe messages without leaking details',
      () {
    final service = AuthService();

    expect(
      service.friendlyCallbackError(
        AuthException('Email link is invalid or has expired', code: 'otp_expired'),
      ),
      contains('verification link has expired'),
    );
    expect(
      service.friendlyCallbackError(
        AuthException('Code verifier could not be found in local storage.'),
      ),
      contains('same device'),
    );
    expect(
      service.friendlyCallbackError(
        AuthException('Invalid flow state', code: 'invalid_grant'),
      ),
      anyOf(contains('expired'), contains('invalid or has already been used')),
    );
    final generic = service.friendlyCallbackError(
      Exception('super-secret-code-123'),
    );
    expect(generic, isNot(contains('super-secret-code-123')));
  });

  test(
      'AuthService.signInWithGoogle passes serverClientId, handles cancellation/errors, and authenticates via Supabase signInWithIdToken',
      () async {
    final unconfigured = AuthService(
      googleWebClientId: '',
      googleSignInProvider: _FakeGoogleSignInProvider(),
    );
    expect(unconfigured.isGoogleOAuthConfigured, isFalse);
    await expectLater(
      unconfigured.signInWithGoogle(),
      throwsA(
        isA<AuthActionException>().having(
          (e) => e.message,
          'message',
          contains('GOOGLE_WEB_CLIENT_ID'),
        ),
      ),
    );

    Map<String, dynamic>? capturedBody;
    Uri? capturedUri;
    final mockHttpClient = MockClient((request) async {
      capturedUri = request.url;
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'access_token': 'sb-access-token',
          'token_type': 'bearer',
          'expires_in': 3600,
          'refresh_token': 'sb-refresh-token',
          'user': {
            'id': 'google-sb-1',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'asha@example.com',
            'app_metadata': {'provider': 'google'},
            'user_metadata': {'full_name': 'Asha Patil'},
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final supabaseClient = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: mockHttpClient,
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

    final googleProvider = _FakeGoogleSignInProvider(
      tokens: const GoogleAuthTokens(idToken: 'google-id-token-123'),
    );
    final authService = AuthService(
      client: supabaseClient,
      googleSignInProvider: googleProvider,
      googleWebClientId: 'web-client-id-123.apps.googleusercontent.com',
    );

    expect(authService.isGoogleOAuthConfigured, isTrue);
    final response = await authService.signInWithGoogle();
    expect(response, isNotNull);
    expect(response!.user?.email, 'asha@example.com');
    expect(
      googleProvider.lastServerClientId,
      'web-client-id-123.apps.googleusercontent.com',
    );
    expect(capturedUri?.queryParameters['grant_type'], 'id_token');
    expect(capturedBody?['provider'], 'google');
    expect(capturedBody?['id_token'], 'google-id-token-123');

    await authService.signOut();
    expect(googleProvider.signOutCalled, isTrue);

    final canceledAuth = AuthService(
      client: supabaseClient,
      googleWebClientId: 'web-client-id-123.apps.googleusercontent.com',
      googleSignInProvider: _FakeGoogleSignInProvider(
        exception: const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
        ),
      ),
    );
    expect(await canceledAuth.signInWithGoogle(), isNull);

    final logs = <String>[];
    final misconfiguredAuth = AuthService(
      client: supabaseClient,
      googleWebClientId: 'http://web-client-id-123.apps.googleusercontent.com/',
      logger: logs.add,
      googleSignInProvider: _FakeGoogleSignInProvider(
        exception: const GoogleSignInException(
          code: GoogleSignInExceptionCode.clientConfigurationError,
          description: 'SHA-1 mismatch',
        ),
      ),
    );
    await expectLater(
      misconfiguredAuth.signInWithGoogle(),
      throwsA(
        isA<AuthActionException>().having(
          (e) => e.message,
          'message',
          contains('Google Credential Manager configuration error'),
        ),
      ),
    );
    expect(
      logs.any(
        (entry) =>
            entry.contains('[GoogleCredentialManager]') &&
            entry.contains('clientConfigurationError') &&
            entry.contains('SHA-1 mismatch'),
      ),
      isTrue,
    );

    logs.clear();
    final platformFailureAuth = AuthService(
      client: supabaseClient,
      googleWebClientId: 'web-client-id-123.apps.googleusercontent.com',
      logger: logs.add,
      googleSignInProvider: _FakeGoogleSignInProvider(
        platformException: PlatformException(
          code: 'sign_in_failed',
          message: 'GetCredentialResponse error returned from framework',
        ),
      ),
    );
    await expectLater(
      platformFailureAuth.signInWithGoogle(),
      throwsA(
        isA<AuthActionException>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('Google Credential Manager failed'),
            contains('sign_in_failed'),
          ),
        ),
      ),
    );
    expect(
      logs.any(
        (entry) =>
            entry.contains('PlatformException') &&
            entry.contains('sign_in_failed') &&
            entry.contains('GetCredentialResponse error returned from framework'),
      ),
      isTrue,
    );

    final invalidClientIdAuth = AuthService(
      client: supabaseClient,
      googleWebClientId: 'GOCSPX-not-a-client-id',
      googleSignInProvider: _FakeGoogleSignInProvider(),
    );
    expect(invalidClientIdAuth.isGoogleOAuthConfigured, isFalse);
    await expectLater(
      invalidClientIdAuth.signInWithGoogle(),
      throwsA(
        isA<AuthActionException>().having(
          (e) => e.message,
          'message',
          contains('Invalid GOOGLE_WEB_CLIENT_ID format'),
        ),
      ),
    );

    final failingSupabaseClient = SupabaseClient(
      'https://example.supabase.co',
      'test-publishable-key',
      httpClient: MockClient(
        (_) async => http.Response(
          jsonEncode({'error': 'invalid_grant', 'error_description': 'Bad ID token'}),
          400,
          headers: {'content-type': 'application/json'},
        ),
      ),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    logs.clear();
    final supabaseFailAuth = AuthService(
      client: failingSupabaseClient,
      googleWebClientId: 'web-client-id-123.apps.googleusercontent.com',
      logger: logs.add,
      googleSignInProvider: _FakeGoogleSignInProvider(
        tokens: const GoogleAuthTokens(idToken: 'google-id-token-123'),
      ),
    );
    await expectLater(
      supabaseFailAuth.signInWithGoogle(),
      throwsA(
        isA<AuthActionException>().having(
          (e) => e.message,
          'message',
          contains('Supabase Google sign-in failed'),
        ),
      ),
    );
    expect(
      logs.any((entry) => entry.contains('[AuthService][Supabase] AuthException')),
      isTrue,
    );
    await failingSupabaseClient.dispose();

    await supabaseClient.dispose();
  });

  test('EnvConfig normalizes and validates Google OAuth Client IDs', () {
    expect(
      EnvConfig.normalizeGoogleClientId(
        ' http://123456-abcdef.apps.googleusercontent.com/ ',
      ),
      '123456-abcdef.apps.googleusercontent.com',
    );
    expect(
      EnvConfig.normalizeGoogleClientId(
        '"https://123456-abcdef.apps.googleusercontent.com//"',
      ),
      '123456-abcdef.apps.googleusercontent.com',
    );
    expect(
      EnvConfig.isValidGoogleClientId('123456-abcdef.apps.googleusercontent.com'),
      isTrue,
    );
    expect(EnvConfig.isValidGoogleClientId('GOCSPX-secret'), isFalse);
    expect(
      EnvConfig.isValidGoogleClientId('http://123456-abcdef.apps.googleusercontent.com/'),
      isFalse,
    );
  });

  testWidgets(
      'SignInScreen handles Google Sign-In loading, cancellation, errors, and dashboard sign-in',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    final canceledAuth = _FakeAuthService(googleSignInCanceled: true);
    await tester.pumpWidget(
      MaterialApp(home: SignInScreen(authService: canceledAuth)),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('signin_google_button')));
    await tester.tap(find.byKey(const Key('signin_google_button')));
    await tester.pumpAndSettle();
    expect(canceledAuth.googleSignInCalls, 1);
    expect(find.text('Google sign-in was cancelled.'), findsOneWidget);
    expect(find.byType(SignInScreen), findsOneWidget);

    final failingAuth = _FakeAuthService(
      googleSignInError: 'Google Sign-In configuration error.',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SignInScreen(
          key: const Key('signin_google_error_screen'),
          authService: failingAuth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('signin_google_button')));
    await tester.tap(find.byKey(const Key('signin_google_button')));
    await tester.pumpAndSettle();
    expect(find.text('Google Sign-In configuration error.'), findsOneWidget);

    final completer = Completer<void>();
    final successAuth = _FakeAuthService(googleSignInCompleter: completer);
    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: true,
        authService: successAuth,
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: successAuth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Guest profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('signin_google_button')));
    await tester.tap(find.byKey(const Key('signin_google_button')));
    await tester.pump();
    expect(find.text('Connecting to Google...'), findsOneWidget);

    completer.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('AP'), findsOneWidget);
  });

  testWidgets(
      'CreateAccountScreen renders Continue with Google, handles cancellation/errors, and routes new Google users from onboarding to dashboard',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    // Unconfigured Google OAuth shows honest guidance on CreateAccountScreen.
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('signup_google_button')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('signup_google_button')));
    await tester.tap(find.byKey(const Key('signup_google_button')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Google Sign-In is not configured yet'),
      findsOneWidget,
    );

    // Cancellation stays on CreateAccountScreen cleanly.
    final canceledAuth = _FakeAuthService(googleSignInCanceled: true);
    await tester.pumpWidget(
      MaterialApp(
        home: CreateAccountScreen(
          key: const Key('signup_google_cancel_screen'),
          authService: canceledAuth,
          repository: _FakeGroundwaterRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('signup_google_button')));
    await tester.tap(find.byKey(const Key('signup_google_button')));
    await tester.pumpAndSettle();
    expect(find.text('Google sign-in was cancelled.'), findsOneWidget);
    expect(find.byType(CreateAccountScreen), findsOneWidget);

    // Onboarding -> Get Started -> CreateAccountScreen -> Continue with Google -> Dashboard.
    SharedPreferences.setMockInitialValues({});
    final newUserAuth = _FakeAuthService(
      googleUser: const User(
        id: 'google-new-user',
        appMetadata: {'provider': 'google'},
        userMetadata: {'name': 'Meera Joshi'},
        aud: 'authenticated',
        email: 'meera.joshi@example.com',
        createdAt: '2026-01-01T00:00:00Z',
      ),
    );
    await tester.pumpWidget(
      AquaSenseApp(
        onboardingCompleted: false,
        authService: newUserAuth,
        repository: _FakeGroundwaterRepository(),
        dashboard: AquaSenseDashboard(
          repository: _FakeGroundwaterRepository(),
          authService: newUserAuth,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);
    await tester.ensureVisible(find.text('Get Started'));
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateAccountScreen), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('signup_google_button')));
    await tester.tap(find.byKey(const Key('signup_google_button')));
    await tester.pumpAndSettle();

    expect(await OnboardingService.isCompleted(), isTrue);
    expect(find.byType(AquaSenseDashboard), findsOneWidget);
    expect(find.text('MJ'), findsOneWidget);
  });
}

class _FakeGoogleSignInProvider implements GoogleSignInProvider {
  _FakeGoogleSignInProvider({
    this.tokens,
    this.exception,
    this.platformException,
  });

  final GoogleAuthTokens? tokens;
  final GoogleSignInException? exception;
  final PlatformException? platformException;
  String? lastServerClientId;
  bool signOutCalled = false;

  @override
  Future<GoogleAuthTokens?> authenticate({
    required String serverClientId,
  }) async {
    lastServerClientId = serverClientId;
    if (exception != null) {
      throw exception!;
    }
    if (platformException != null) {
      throw platformException!;
    }
    return tokens;
  }

  @override
  Future<void> signOut() async {
    signOutCalled = true;
  }
}
