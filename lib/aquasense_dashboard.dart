import 'dart:async';
import 'dart:math' as math;
import 'widgets/home_coverage.dart' as coverage;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/annual_resource_model.dart';
import 'models/district_model.dart';
import 'models/forecast_model.dart';
import 'models/model_parsing.dart';
import 'models/pdf_report_models.dart';
import 'models/rainfall_observed_model.dart';
import 'widgets/pdf_report_screen.dart';
import 'widgets/what_if_screen.dart';
import 'widgets/personal_plan.dart';
import 'widgets/scarcity_screen.dart';
import 'device/annual.dart';
import 'models/water_history_model.dart';
import 'repositories/groundwater_repository.dart';
import 'screens/create_account_screen.dart';
import 'screens/sign_in_screen.dart';
import 'services/auth_service.dart';
import 'services/conservation_advisor.dart';
import 'device/forecast.dart';
import 'widgets/regional_assessment_screen.dart';
import 'widgets/aquasense_district_map.dart';

const _ink = AquaSenseTheme.ink,
    _sea = AquaSenseTheme.sea,
    _sky = AquaSenseTheme.sky,
    _line = AquaSenseTheme.line,
    _muted = AquaSenseTheme.muted,
    _green = AquaSenseTheme.green,
    _orange = AquaSenseTheme.orange,
    _red = AquaSenseTheme.red,
    _grey = AquaSenseTheme.grey,
    _light = AquaSenseTheme.light;

const _unavailableText = 'Data unavailable';
const _forecastPendingText = 'Forecast pending';

Color _riskColor(RiskCategory category) {
  switch (category) {
    case RiskCategory.low:
      return _green;
    case RiskCategory.moderate:
      return AquaSenseTheme.yellow;
    case RiskCategory.high:
      return _orange;
    case RiskCategory.critical:
      return _red;
    case RiskCategory.unknown:
      return _grey;
  }
}

Widget _text(
  String s, [
  double size = 14,
  Color color = _ink,
  FontWeight weight = FontWeight.w500,
]) =>
    Text(
      s,
      style: TextStyle(
        fontSize: size,
        color: color,
        fontWeight: weight,
        height: 1.35,
      ),
    );

Widget _title(String s) => _text(s, 17, _ink, FontWeight.w700);

Widget _stack(List<Widget> items, [double gap = 8]) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: gap,
      children: items,
    );

Widget _card(List<Widget> items, {Color border = _line}) => Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08102a43),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: _stack(items),
      ),
    );

Widget _badge(String label, {Color? color}) {
  final c = color ?? _riskColor(RiskCategory.fromRaw(label));
  return Container(
    padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 9),
    decoration: BoxDecoration(
      color: c.withAlpha(26),
      borderRadius: BorderRadius.circular(20),
    ),
    child: _text(label, 12, c, FontWeight.bold),
  );
}

class AquaSenseDashboard extends StatefulWidget {
  const AquaSenseDashboard({
    super.key,
    this.onMap,
    this.repository,
    this.authService,
  });

  /// Optional callback to open an external GIS page with the selected district name.
  final ValueChanged<String>? onMap;

  /// Optional repository override for testing.
  final GroundwaterRepository? repository;

  /// Optional auth service override for testing.
  final AuthService? authService;

  @override
  State<AquaSenseDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<AquaSenseDashboard> {
  late GroundwaterRepository _repository;
  late AuthService _authService;
  StreamSubscription<AuthState>? _authSubscription;
  User? _currentUser;
  final ScrollController scroll = ScrollController();

  int tab = 0;
  int _predictionSubTab = 0; // 0 = Groundwater, 1 = Rainfall
  bool unread = true;

  bool _isInitialLoading = true;
  bool _isDistrictLoading = false;
  String? _initialError;
  String? _districtError;

  List<District> _districts = const [];
  District? _selectedDistrict;
  List<WaterHistory> _history = const [];
  List<RainfallObserved> _rainfallObserved = const [];
  AnnualResource? _annualResource;
  Forecast? _latestForecast;
  List<Forecast> _forecastHistory = const [];
  List<RegionalRisk> _regionalRisks = const [];

  int _districtRequestSeq = 0;
  int _initialRequestSeq = 0;

  final GlobalKey<FormState> _v1FormKey = GlobalKey<FormState>();
  final TextEditingController _v1PrevLevelController = TextEditingController();
  final TextEditingController _v1MonthsGapController = TextEditingController();
  int _v1TargetMonth = DateTime.now().month;
  bool _isV1Predicting = false;
  double? _v1PredictedLevelMBgl;
  String? _v1PredictionDistrict;
  int? _v1PredictionMonth;
  String? _v1PredictionSeason;
  String? _v1PredictionError;
  int _v1PredictSeq = 0;

  static const List<String> _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? GroundwaterRepository();
    _authService = widget.authService ?? AuthService();
    _currentUser = _authService.currentUser;
    _authSubscription = _authService.onAuthStateChange.listen(
      (authState) {
        if (!mounted) return;
        setState(() {
          _currentUser = authState.event == AuthChangeEvent.signedOut
              ? null
              : (authState.session?.user ?? _authService.currentUser);
        });
      },
      // Deep-link/callback failures are surfaced by the root AquaSenseApp.
      onError: (Object error, StackTrace stackTrace) {},
    );
    _loadInitialData();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    scroll.dispose();
    _v1PrevLevelController.dispose();
    _v1MonthsGapController.dispose();
    super.dispose();
  }

  String get _modeLabel =>
      _repository.isDemoMode ? 'Demo Data' : 'Historical Data';

  Color get _modeColor => _repository.isDemoMode ? _sea : _green;

  Future<void> _loadInitialData({bool showLoader = true}) async {
    final initSeq = ++_initialRequestSeq;
    if (showLoader && mounted) {
      setState(() {
        _isInitialLoading = true;
        _initialError = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        _repository.getDistricts(),
        _repository.getRegionalRisks(),
      ]);

      if (!mounted || initSeq != _initialRequestSeq) return;

      final districts = results[0] as List<District>;
      final regionalRisks = results[1] as List<RegionalRisk>;

      District? nextSelected;
      if (districts.isNotEmpty) {
        final previousId = _selectedDistrict?.districtId;
        if (previousId != null) {
          for (final d in districts) {
            if (d.districtId == previousId) {
              nextSelected = d;
              break;
            }
          }
        }
        nextSelected ??= _findDefaultDistrict(districts);
      }

      setState(() {
        _districts = districts;
        _regionalRisks = regionalRisks;
        _selectedDistrict = nextSelected;
        _isInitialLoading = false;
        _initialError = null;
        if (nextSelected == null) {
          _history = const [];
          _rainfallObserved = const [];
          _annualResource = null;
          _latestForecast = null;
          _forecastHistory = const [];
          _districtError = null;
        }
      });

      if (nextSelected != null) {
        await _loadDistrictDetails(nextSelected.districtId);
      }
    } catch (error) {
      if (!mounted || initSeq != _initialRequestSeq) return;
      setState(() {
        _isInitialLoading = false;
        _initialError = _formatError(error);
      });
    }
  }

  District _findDefaultDistrict(List<District> districts) {
    for (final district in districts) {
      if (district.name.trim().toLowerCase() == 'pune') {
        return district;
      }
    }
    return districts.first;
  }

  Future<void> _loadDistrictDetails(String districtId) async {
    final requestSeq = ++_districtRequestSeq;
    if (mounted) {
      setState(() {
        _isDistrictLoading = true;
        _districtError = null;
      });
    }

    try {
      final results = await Future.wait<dynamic>([
        _repository.getWaterHistory(districtId),
        _repository.getRainfallObserved(districtId),
        _repository.getLatestAnnualResource(districtId),
        _repository.getLatestForecast(districtId),
        _repository.getForecastHistory(districtId),
      ]);

      if (!mounted || requestSeq != _districtRequestSeq) return;

      final history = List<WaterHistory>.from(results[0] as List<WaterHistory>)
        ..sort((a, b) => _compareNullableDates(a.quarterStart, b.quarterStart));
      final rainfall =
          List<RainfallObserved>.from(results[1] as List<RainfallObserved>)
            ..sort((a, b) =>
                _compareNullableDates(a.quarterStart, b.quarterStart));
      final annualResource = results[2] as AnnualResource?;
      final latestForecast = results[3] as Forecast?;
      final forecastHistory =
          _deduplicateForecasts(results[4] as List<Forecast>);

      setState(() {
        _history = history;
        _rainfallObserved = rainfall;
        _annualResource = annualResource;
        _latestForecast = latestForecast;
        _forecastHistory = forecastHistory;
        _isDistrictLoading = false;
        _districtError = null;
      });
    } catch (error) {
      if (!mounted || requestSeq != _districtRequestSeq) return;
      setState(() {
        _isDistrictLoading = false;
        _districtError = _formatError(error);
      });
    }
  }

  static int _compareNullableDates(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  List<Forecast> _deduplicateForecasts(List<Forecast> raw) {
    final byQuarter = <DateTime, Forecast>{};
    for (final item in raw) {
      final target = item.targetQuarter;
      if (target == null) continue;
      final existing = byQuarter[target];
      if (existing == null) {
        byQuarter[target] = item;
      } else {
        final existingAsOf = existing.asOf;
        final itemAsOf = item.asOf;
        if (existingAsOf == null ||
            (itemAsOf != null && !itemAsOf.isBefore(existingAsOf))) {
          byQuarter[target] = item;
        }
      }
    }
    final deduped = byQuarter.values.toList()
      ..sort((a, b) => a.targetQuarter!.compareTo(b.targetQuarter!));
    return deduped;
  }

  String _formatError(Object error) {
    final message = error.toString().trim();
    if (message.isEmpty) {
      return 'Unable to load groundwater data. Please try again.';
    }
    return 'Unable to load groundwater data. Please check your connection and try again.';
  }

  Future<void> _onRefresh() async {
    await _loadInitialData(showLoader: false);
  }

  void _selectDistrict(District district) {
    if (_selectedDistrict?.districtId == district.districtId &&
        _districtError == null) {
      return;
    }
    setState(() {
      _selectedDistrict = district;
      _history = const [];
      _rainfallObserved = const [];
      _annualResource = null;
      _latestForecast = null;
      _forecastHistory = const [];
      _districtError = null;
      _v1PredictSeq++;
      _isV1Predicting = false;
      _v1PredictedLevelMBgl = null;
      _v1PredictionDistrict = null;
      _v1PredictionMonth = null;
      _v1PredictionSeason = null;
      _v1PredictionError = null;
    });
    _loadDistrictDetails(district.districtId);
  }

  String _seasonForMonth(int month) {
    switch (month) {
      case 12:
      case 1:
      case 2:
        return 'winter';
      case 3:
      case 4:
      case 5:
        return 'pre_monsoon';
      case 6:
      case 7:
      case 8:
      case 9:
        return 'monsoon';
      case 10:
      case 11:
        return 'post_monsoon';
      default:
        return 'winter';
    }
  }

  String _formatV1PredictionError(Object error) {
    if (error is TimeoutException) {
      return 'Prediction timed out. Try again.';
    }
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty) {
      return 'Unable to fetch groundwater prediction. Please try again.';
    }
    return raw;
  }

  Future<void> _submitV1Prediction() async {
    if (_isV1Predicting) return;
    FocusScope.of(context).unfocus();

    final district = _selectedDistrict;
    if (district == null || district.name.trim().isEmpty) {
      setState(() {
        _v1PredictedLevelMBgl = null;
        _v1PredictionError = 'Please select a district before predicting.';
      });
      return;
    }

    if (!(_v1FormKey.currentState?.validate() ?? false)) {
      return;
    }

    final previousLevel = double.parse(_v1PrevLevelController.text.trim());
    final monthsSincePrevious =
        double.parse(_v1MonthsGapController.text.trim());
    final month = _v1TargetMonth;
    final season = _seasonForMonth(month);
    final reqSeq = ++_v1PredictSeq;

    setState(() {
      _isV1Predicting = true;
      _v1PredictionError = null;
      _v1PredictedLevelMBgl = null;
      _v1PredictionDistrict = null;
      _v1PredictionMonth = null;
      _v1PredictionSeason = null;
    });

    try {
      final predictedLevel = await DeviceGroundwater.predict(
        district: district.name,
        month: month,
        season: season,
        previousLevel: previousLevel,
        monthsSincePrevious: monthsSincePrevious,
      );

      if (!mounted || reqSeq != _v1PredictSeq) return;
      setState(() {
        _isV1Predicting = false;
        _v1PredictedLevelMBgl = predictedLevel;
        _v1PredictionDistrict = district.displayLabel;
        _v1PredictionMonth = month;
        _v1PredictionSeason = season;
      });
    } catch (error) {
      if (!mounted || reqSeq != _v1PredictSeq) return;
      setState(() {
        _isV1Predicting = false;
        _v1PredictedLevelMBgl = null;
        _v1PredictionError = _formatV1PredictionError(error);
      });
    }
  }

  void _toggleDemoMode(bool enableDemo) {
    if (_repository.isDemoMode == enableDemo) return;
    _districtRequestSeq++;
    setState(() {
      _repository = _repository.copyWithMode(enableDemo);
      _history = const [];
      _rainfallObserved = const [];
      _annualResource = null;
      _latestForecast = null;
      _forecastHistory = const [];
      _regionalRisks = const [];
      _districtError = null;
    });
    _loadInitialData();
  }

  void go(int i) {
    if (i == 2 && widget.onMap != null && _selectedDistrict != null) {
      widget.onMap!(_selectedDistrict!.name);
      return;
    }
    if (scroll.hasClients) scroll.jumpTo(0);
    setState(() => tab = i);
  }

  void details(String title, Widget content) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: _stack([
            _title(title),
            content,
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ], 16),
        ),
      ),
    );
  }

  Future<void> _openDistrictSearch() async {
    if (_districts.isEmpty) return;
    final picked = await showModalBottomSheet<District>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (_) => DistrictSearchSheet(
        districts: _districts,
        selectedDistrict: _selectedDistrict,
      ),
    );
    if (picked != null && mounted) {
      _selectDistrict(picked);
    }
  }

  Future<void> _openRegionalSeeAll() async {
    final picked = await Navigator.of(context).push<District>(
      MaterialPageRoute(
        builder: (_) => RegionalAssessmentScreen(
          assessments: _regionalRisks,
          selectedDistrict: _selectedDistrict,
          isDemoMode: _repository.isDemoMode,
        ),
      ),
    );
    if (picked != null && mounted) {
      _selectDistrict(picked);
    }
  }

  WaterHistory? get _latestDepthRecord {
    for (int i = _history.length - 1; i >= 0; i--) {
      if (_history[i].depthMBgl != null) return _history[i];
    }
    return null;
  }

  WaterHistory? get _previousDepthRecord {
    final latest = _latestDepthRecord;
    if (latest == null) return null;
    final latestIdx = _history.indexOf(latest);
    for (int i = latestIdx - 1; i >= 0; i--) {
      if (_history[i].depthMBgl != null) return _history[i];
    }
    return null;
  }

  WaterHistory? get _latestWellRecord {
    for (int i = _history.length - 1; i >= 0; i--) {
      if (_history[i].wellCount != null) return _history[i];
    }
    return null;
  }

  /// Active rainfall observations: uses `rainfall_observed` in real data mode,
  /// and falls back to demo `water_history` rainfall only when demo mode is active.
  List<RainfallObserved> get _effectiveRainfallObservations {
    if (!_repository.isDemoMode) {
      return _rainfallObserved;
    }
    return _history
        .where((h) => h.quarterStart != null)
        .map(
          (h) => RainfallObserved(
            districtId: h.districtId,
            quarterStart: h.quarterStart,
            reportedMm: h.rainfallMm,
            reportingDays: h.rainfallDays,
            quarterDays: h.quarterDays,
          ),
        )
        .toList();
  }

  RainfallObserved? get _latestRainfallRecord {
    final list = _effectiveRainfallObservations;
    for (int i = list.length - 1; i >= 0; i--) {
      if (list[i].reportedMm != null) return list[i];
    }
    return list.isNotEmpty ? list.last : null;
  }

  /// Calculates annual depth change (m/year BGL) only when >= 2 chronological
  /// depth measurements exist across a non-zero date span.
  double? get _depthTrendPerYear {
    final valid = _history
        .where((h) => h.quarterStart != null && h.depthMBgl != null)
        .toList();
    if (valid.length < 2) return null;
    final first = valid.first;
    final last = valid.last;
    final days = last.quarterStart!.difference(first.quarterStart!).inDays;
    if (days <= 0) return null;
    final years = days / 365.25;
    return (last.depthMBgl! - first.depthMBgl!) / years;
  }

  String _formatNumber(double value, {int decimals = 1}) {
    final fixed = value.toStringAsFixed(decimals);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final negative = intPart.startsWith('-');
    final digits = negative ? intPart.substring(1) : intPart;
    final buf = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final posFromEnd = digits.length - i;
      buf.write(digits[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buf.write(',');
      }
    }
    final formattedInt = negative ? '-$buf' : buf.toString();
    return parts.length > 1 ? '$formattedInt.${parts[1]}' : formattedInt;
  }

  Widget get _demoBanner {
    if (!_repository.isDemoMode) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _sky.withAlpha(32),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _sea.withAlpha(70)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 17, color: _sea),
          const SizedBox(width: 8),
          Expanded(
            child: _text(
              'Demonstration mode: showing demo records only (is_demo = true).',
              12,
              _ink,
            ),
          ),
        ],
      ),
    );
  }

  Widget get region {
    if (_districts.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('district_selector_button'),
        borderRadius: BorderRadius.circular(12),
        onTap: _openDistrictSearch,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Maharashtra District (${_districts.length})',
            prefixIcon: const Icon(Icons.location_on_outlined, color: _sea),
            suffixIcon: const Icon(Icons.search, color: _muted),
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderSide: const BorderSide(color: _line),
              borderRadius: BorderRadius.circular(12),
            ),
            border: OutlineInputBorder(
              borderSide: const BorderSide(color: _line),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            _selectedDistrict?.displayLabel ?? _unavailableText,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              color: _ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget metric(String title, String value, String hint, Color color) => _card([
        _text(title, 12, _muted),
        Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _text(value, 24, _ink, FontWeight.bold),
          ),
        ),
        _text(hint, 12, color),
      ]);

  String? _manualDistrictKey;

  List<(String,double,int)> get _monthlySites {
    if (_repository.isDemoMode) return const [];
    return coverage.sensorMonths[_selectedDistrict?.name.trim()] ?? const [];
  }

  bool get _showMonthlySites => _monthlySites.isNotEmpty &&
      _manualDistrictKey != _selectedDistrict?.districtId;

  Widget get metrics {
    final latestDepthRec = _latestDepthRecord;
    final prevDepthRec = _previousDepthRecord;

    String depthValue = _unavailableText;
    String depthHint = 'No depth observations';
    Color depthColor = _grey;
    if (latestDepthRec?.depthMBgl != null) {
      final depth = latestDepthRec!.depthMBgl!;
      depthValue = '${depth.toStringAsFixed(2)} m';
      final quarter = latestDepthRec.quarterLabel();
      if ((latestDepthRec.wellCount ?? 0) < 3 || (prevDepthRec != null && (prevDepthRec.wellCount ?? 0) < 3)) {
        depthHint = '$quarter • Limited coverage';
        depthColor = _orange;
      } else if (prevDepthRec?.depthMBgl != null) {
        final delta = depth - prevDepthRec!.depthMBgl!;
        if (delta > 0.05) {
          depthHint = '$quarter • +${delta.toStringAsFixed(2)} m (declining)';
          depthColor = _red;
        } else if (delta < -0.05) {
          depthHint = '$quarter • ${delta.toStringAsFixed(2)} m (recovering)';
          depthColor = _green;
        } else {
          depthHint = '$quarter • Stable vs prev.';
          depthColor = _muted;
        }
      } else {
        depthHint = 'Measured $quarter';
        depthColor = _muted;
      }
    }

    final rainRecord = _latestRainfallRecord;
    final grid = _repository.isDemoMode || rainRecord?.reportedMm != null ? null : coverage.gridRain[_selectedDistrict?.districtId];
    String rainValue = _unavailableText;
    String rainHint = 'No rainfall observations';
    Color rainColor = _grey;
    if (grid != null) {
      rainValue = '${grid.last.toStringAsFixed(1)} mm';
      rainHint = 'Q4 2025 • NASA POWER grid';
      rainColor = _sea;
    }
    if (rainRecord?.reportedMm != null) {
      rainValue = '${_formatNumber(rainRecord!.reportedMm!, decimals: 1)} mm';
      final quarter = rainRecord.quarterLabel();
      if (rainRecord.hasCoverageCounts) {
        rainHint =
            '$quarter • ${rainRecord.reportingDays}/${rainRecord.quarterDays} days';
        rainColor = rainRecord.hasIncompleteCoverage ? _orange : _green;
      } else {
        rainHint = 'Measured $quarter';
        rainColor = _muted;
      }
    }

    final resource = _annualResource;
    String stageValue = _unavailableText;
    String stageHint = _repository.isDemoMode
        ? 'Real assessment disabled in demo mode'
        : 'No annual resource data';
    Color stageColor = _grey;
    if (resource?.stageOfExtractionPct != null) {
      stageValue = '${resource!.stageOfExtractionPct!.toStringAsFixed(2)}%';
      final yearStr = resource.referenceYear != null
          ? 'Ref. ${resource.referenceYear}'
          : 'Ref. year N/A';
      stageHint = '$yearStr • ${resource.displayCategory}';
      stageColor = AquaSenseTheme.extractionColor(resource.extractionCategory);
    }

    final wellRecord = _latestWellRecord;
    String wellsValue = _unavailableText;
    String wellsHint = 'No well count records';
    Color wellsColor = _grey;
    if (wellRecord?.wellCount != null) {
      wellsValue = '${wellRecord!.wellCount}';
      wellsHint = 'Manual survey • ${wellRecord.quarterLabel()}';
      wellsColor = _muted;
    }

    final sensorMode = _showMonthlySites;
    if (sensorMode) {
      final latest = _monthlySites.last;
      depthValue = '${latest.$2.toStringAsFixed(2)} m';
      depthHint = '${latest.$1} 2026 • Provisional';
      depthColor = _orange;
      wellsValue = '${latest.$3}';
      wellsHint = 'Sensors • ${latest.$1} 2026';
      wellsColor = _sea;
    }
    final items = [
      metric(
        sensorMode ? 'Median sensor depth' : 'Latest Groundwater Depth (m BGL)',
        depthValue,
        depthHint,
        depthColor,
      ),
      metric(grid == null ? 'Reported Rainfall (mm)' : 'Estimated rainfall', rainValue, rainHint, rainColor),
      metric(
        'Groundwater Extraction Stage (%)',
        stageValue,
        stageHint,
        stageColor,
      ),
      metric('Wells reporting', wellsValue, wellsHint, wellsColor),
    ];

    return LayoutBuilder(
      builder: (ctx, b) =>
          b.maxWidth < 310 || MediaQuery.textScalerOf(ctx).scale(14) > 17
              ? _stack(items)
              : _stack([
                  for (int i = 0; i < 4; i += 2)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: items[i]),
                          const SizedBox(width: 12),
                          Expanded(child: items[i + 1]),
                        ],
                      ),
                    ),
                ], 12),
    );
  }

  /// Official annual groundwater extraction assessment card (`annual_resources`).
  Widget get extractionAssessment {
    final resource = _annualResource;
    final districtName = _selectedDistrict?.name ?? 'District';
    final category =
        resource?.extractionCategory ?? ExtractionCategory.unknown;
    final categoryColor = AquaSenseTheme.extractionColor(category);
    final yearText = resource?.referenceYear != null
        ? 'Reference Year: ${resource!.referenceYear}'
        : 'Reference Year: $_unavailableText';
    final stageText = resource?.stageOfExtractionPct != null
        ? 'Extraction Stage: ${resource!.stageOfExtractionPct!.toStringAsFixed(2)}%'
        : 'Extraction Stage: $_unavailableText';
    final sourceText = (resource?.source ?? '').trim();

    return _card([
      Row(
        children: [
          Expanded(
            child: _stack([
              _title('Groundwater Extraction Assessment'),
              _text(
                '$districtName • $yearText',
                12,
                _muted,
              ),
            ], 3),
          ),
          _badge(
            resource?.displayCategory ?? category.label,
            color: categoryColor,
          ),
        ],
      ),
      _text(stageText, 14, _ink, FontWeight.w600),
      _text(
        sourceText.isNotEmpty
            ? 'Source: $sourceText • Annual resource assessment (not an ML forecast)'
            : 'Annual resource assessment from official groundwater records (not an ML forecast)',
        12,
        _muted,
      ),
    ]);
  }

  /// Forecast status card for Predictions / alerts (never fabricates predictions).
  Widget get risk {
    final forecast = _latestForecast;
    final districtName = _selectedDistrict?.name ?? 'District';
    final hasForecast = forecast != null;
    final category = forecast?.riskCategory ?? RiskCategory.unknown;
    final badgeLabel = hasForecast ? category.label : _forecastPendingText;
    final badgeColor = hasForecast ? _riskColor(category) : _grey;
    final quarterInfo = forecast?.targetQuarter != null
        ? 'Target ${forecast!.targetQuarterLabel()}'
        : _forecastPendingText;
    final scoreInfo = forecast?.riskScore != null
        ? 'Risk score: ${forecast!.riskScore}/100'
        : hasForecast
            ? 'Risk score: $_unavailableText'
            : 'Awaiting FastAPI forecast';

    return _card([
      Row(
        children: [
          Expanded(
            child: _stack([
              _text('ML Forecast Status', 15, _ink, FontWeight.bold),
              _text('$districtName • $quarterInfo • $scoreInfo', 12, _muted),
            ], 3),
          ),
          _badge(badgeLabel, color: badgeColor),
        ],
      ),
    ]);
  }

  Widget chart(bool rain) {
    final title = rain ? 'Rainfall Overview' : 'Groundwater Trends';
    if (rain) {
      final allRain = _effectiveRainfallObservations
          .where((r) => r.quarterStart != null)
          .toList();
      final validRain = allRain.where((r) => r.reportedMm != null).toList();
      final latestRain = _latestRainfallRecord;
      final grid = _repository.isDemoMode ? null : coverage.gridRain[_selectedDistrict?.districtId];
      if (validRain.isEmpty && grid != null) {
        return _card([
          _title('Estimated rainfall • 2025'),
          _text('No station reports available here. NASA POWER estimates for the grid near the district pin, in mm.',13,_muted),
          coverage.CoverageBars([for(int i=0;i<4;i++) ('Q${i+1}',grid[i],0)]),
        ]);
      }
      final hasPartial = validRain.any((r) => r.hasIncompleteCoverage);

      String? coverageSummary;
      if (latestRain != null && latestRain.reportedMm != null) {
        final mmStr = _formatNumber(latestRain.reportedMm!, decimals: 1);
        if (latestRain.hasCoverageCounts) {
          coverageSummary =
              'Latest ${latestRain.quarterLabel()}: $mmStr mm '
              '(${latestRain.reportingDays} of ${latestRain.quarterDays} days reported'
              '${latestRain.hasIncompleteCoverage ? ' — incomplete coverage' : ''})';
        } else {
          coverageSummary = 'Latest ${latestRain.quarterLabel()}: $mmStr mm';
        }
      }

      return _card([
        Row(
          children: [
            Expanded(child: _title(title)),
            _badge(
              validRain.isEmpty ? 'No Data' : '${validRain.length}Q',
              color: validRain.isEmpty ? _grey : _sea,
            ),
          ],
        ),
        _text(
          'Observed quarterly rainfall (mm) • Missing quarters are never treated as zero',
          13,
          _muted,
        ),
        if (coverageSummary != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: (latestRain?.hasIncompleteCoverage == true
                      ? _orange
                      : _sea)
                  .withAlpha(20),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  latestRain?.hasIncompleteCoverage == true
                      ? Icons.warning_amber_rounded
                      : Icons.water_drop_outlined,
                  size: 16,
                  color: latestRain?.hasIncompleteCoverage == true
                      ? _orange
                      : _sea,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _text(
                    coverageSummary,
                    12,
                    _ink,
                    FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        if (validRain.isEmpty)
          _emptyChartBox('No observed rainfall measurements available.')
        else ...[
          Semantics(
            label:
                'Observed rainfall across ${validRain.length} quarters for ${_selectedDistrict?.name ?? 'district'}',
            child: AspectRatio(
              aspectRatio: 2.2,
              child: CustomPaint(
                painter: _RainfallPlot(allRain),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 16,
            runSpacing: 4,
            children: [
              _text('■ Full coverage', 12, _sea),
              if (hasPartial) _text('■ Incomplete coverage', 12, _orange),
              if (validRain.length >= 2) _text('┄ Observed avg', 12, _muted),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => details(
                'Observed Rainfall Coverage',
                _stack([
                  for (final obs in validRain.reversed)
                    Row(
                      children: [
                        Expanded(
                          child: _stack([
                            _text(
                              '${obs.quarterLabel()} • ${_formatNumber(obs.reportedMm!, decimals: 1)} mm',
                              14,
                              _ink,
                              FontWeight.w600,
                            ),
                            _text(
                              obs.coverageLabel ?? 'Coverage days unavailable',
                              12,
                              obs.hasIncompleteCoverage ? _orange : _muted,
                            ),
                          ], 2),
                        ),
                        if (obs.hasIncompleteCoverage)
                          _badge('Partial', color: _orange)
                        else if (obs.hasCoverageCounts)
                          _badge('Complete', color: _green),
                      ],
                    ),
                ], 10),
              ),
              child: const Text('View coverage details'),
            ),
          ),
        ],
      ]);
    }

    final depthHistory = _history
        .where((h) => h.quarterStart != null && h.depthMBgl != null)
        .toList();
    final predictedPoints = _forecastHistory
        .where((f) => f.targetQuarter != null && f.predictedDepthMBgl != null)
        .toList();

    final hasData = depthHistory.isNotEmpty || predictedPoints.isNotEmpty;
    final totalQuarters = depthHistory.length + predictedPoints.length;
    final hasGaps = _hasQuarterGaps(depthHistory);
    final sparse = depthHistory.isNotEmpty && (depthHistory.length < 3 || depthHistory.any((h)=>(h.wellCount??0)<3));
    final sensors = _monthlySites;
    final count = sensors.length;
    final sensorMode = _showMonthlySites;
    final coverageColor = count == 12 ? _green : count >= 6
        ? const Color(0xff896800) : count > 0 ? _orange : _grey;
    return _card([
      Row(
        children: [
          Expanded(child: _title(title)),
          _badge(
            sensorMode ? '$count/12' : hasData ? '${totalQuarters}Q' : 'No Data',
            color: sensorMode ? coverageColor : hasData ? _sea : _grey,
          ),
        ],
      ),
      if (!_repository.isDemoMode)
        _text(count == 0 ? 'Historical records only • No qualifying sensor months in 2026'
             : '2026 coverage • $count of 12 months', 14, coverageColor, FontWeight.w600),
      if (count > 0)
        Wrap(spacing: 8, runSpacing: 4, children: [
          ChoiceChip(label: const Text('2026 Sensor Data'), selected: sensorMode,
            onSelected: (_) => setState(() { _manualDistrictKey = null; })),
          ChoiceChip(label: const Text('Historical Data'), selected: !sensorMode,
            onSelected: (_) => setState(() { _manualDistrictKey = _selectedDistrict?.districtId; })),
        ]),
      if (sensorMode) ...[
        _text('Monthly median depth • metres below ground', 15, _ink, FontWeight.w600),
        _text('Provisional sensor readings. Sensor sign is unverified. Well locations may change. Manual surveys use a separate network.',13,_orange),
        coverage.CoverageBars(sensors),
        _text('Only months with at least 3 sites and 10 reporting days per site appear. Missing months are omitted.',13,_muted),
        if (sensors.last.$1 == 'Dec') _text('December includes records through 17 Dec only.',13,_muted),
      ] else ...[
      _text(
        'Historical depth (m BGL) • Increasing depth means declining groundwater levels',
        13,
        _muted,
      ),
      if(sparse) _text('Limited coverage. Dots show quarterly readings. The wells sampled can change, so differences may not reflect a district trend.',13,_orange),
      if (!hasData)
        _emptyChartBox('No groundwater depth or forecast records available.')
      else ...[
        Semantics(
          label:
              'Quarterly groundwater depth chart for ${_selectedDistrict?.name ?? 'district'}',
          child: AspectRatio(
            aspectRatio: 2.0,
            child: CustomPaint(
              painter: _GroundwaterPlot(depthHistory, predictedPoints),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 4,
          children: [
            if (depthHistory.isNotEmpty) _text(sparse ? '● Manual readings (m BGL)' : '━ Historical (m BGL)', 12, _sea),
            if (hasGaps) _text('• Gaps = missing quarters', 12, _muted),
            if (predictedPoints.isNotEmpty) _text('┄ Forecast', 12, _muted),
          ],
        ),
      ],
    ],
    ]);
  }

  bool _hasQuarterGaps(List<WaterHistory> history) {
    if (history.length < 2) return false;
    for (int i = 1; i < history.length; i++) {
      final prev = ModelParsing.quarterIndex(history[i - 1].quarterStart);
      final curr = ModelParsing.quarterIndex(history[i].quarterStart);
      if (prev != null && curr != null && curr - prev > 1) {
        return true;
      }
    }
    return false;
  }

  Widget _emptyChartBox(String detail) => Container(
        height: 120,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xfff8fbfd),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _line),
        ),
        child: _stack([
          Center(child: _text(_unavailableText, 14, _ink, FontWeight.w600)),
          Center(child: _text(detail, 12, _muted)),
        ], 4),
      );

  Widget get regional {
    final topFive = _regionalRisks.take(5).toList();
    return _card([
      Row(
        children: [
          Expanded(child: _title('Regional Groundwater Assessment')),
          if (_regionalRisks.isNotEmpty)
            TextButton(
              onPressed: _openRegionalSeeAll,
              child: const Text('See all'),
            ),
        ],
      ),
      _text(
        'Top districts by groundwater extraction stage (%) • Tap to view details',
        12,
        _muted,
      ),
      if (topFive.isEmpty)
        _text(_unavailableText, 13, _muted)
      else
        for (final item in topFive) ...[
          const Divider(height: 6, color: _line),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _selectDistrict(item.district),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: _stack([
                      _text(
                        item.district.displayLabel,
                        14,
                        item.district == _selectedDistrict ? _sea : _ink,
                        item.district == _selectedDistrict
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                      _text(_regionalSubtitle(item), 12, _muted),
                    ], 3),
                  ),
                  const SizedBox(width: 8),
                  _badge(
                    item.annualResource?.displayCategory ??
                        item.extractionCategory.label,
                    color: AquaSenseTheme.extractionColor(
                      item.extractionCategory,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
    ]);
  }

  String _regionalSubtitle(RegionalRisk item) {
    final stage = item.stageOfExtractionPct;
    final year = item.annualResource?.referenceYear;
    final depth = item.latestHistory?.depthMBgl;
    final stageStr = stage != null
        ? 'Extraction ${stage.toStringAsFixed(2)}%'
        : 'Extraction N/A';
    final yearStr = year != null ? 'Ref. $year' : null;
    final depthStr =
        depth != null ? '${depth.toStringAsFixed(2)} m BGL' : 'Depth N/A';
    return [stageStr, ?yearStr, depthStr].join(' • ');
  }

  Widget get insight {
    final forecast = _latestForecast;
    final recommendation = forecast?.recommendation?.trim();
    final hasRecommendation =
        recommendation != null && recommendation.isNotEmpty;
    final districtName = _selectedDistrict?.name ?? 'this district';

    final String summary;
    if (forecast == null) {
      summary =
          '$_forecastPendingText for $districtName. Official historical groundwater and extraction assessments remain available while the FastAPI ML forecasting service is being integrated.';
    } else if (hasRecommendation) {
      summary = recommendation;
    } else {
      final riskLabel = forecast.riskCategory.label;
      final predStr = forecast.predictedDepthMBgl != null
          ? '${forecast.predictedDepthMBgl!.toStringAsFixed(2)} m BGL'
          : _unavailableText;
      summary =
          '$districtName predicted depth (${forecast.targetQuarterLabel()}): $predStr. Scarcity risk: $riskLabel.';
    }

    return _card([
      Row(
        children: [
          const Icon(Icons.psychology_outlined, color: _sea),
          const SizedBox(width: 8),
          Expanded(child: _title('ML Forecast Insights')),
          if ((forecast?.modelVersion ?? '').trim().isNotEmpty)
            _text(forecast!.modelVersion!.trim(), 11, _muted)
          else if (forecast == null)
            _badge(_forecastPendingText, color: _grey),
        ],
      ),
      _text(summary, 14, _muted),
      if (tab != 1)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _ink),
          onPressed: () => go(1),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Open Predictions'),
        ),
    ], border: const Color(0xff90d3ca));
  }

  List<String> get _ruleBasedRecommendations {
    return ConservationAdvisor.buildRecommendations(
      districtName: _selectedDistrict?.name ?? 'District',
      annualResource: _annualResource,
      latestDepthRecord: _latestDepthRecord,
      depthTrendPerYear: _depthTrendPerYear,
      latestRainfall: _latestRainfallRecord,
    );
  }

  final _planSession = PlanSession();

  void _openPlan() {
    final district = _selectedDistrict;
    if (district == null || _isDistrictLoading || _districtError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a district and wait for its data to load.')),
      );
      return;
    }
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => PersonalPlan(
        session: _planSession,
        user: _currentUser?.id ?? 'guest',
        district: district,
        history: _history,
        resource: _annualResource,
        demo: _repository.isDemoMode,
      ),
    ));
  }

  Widget get actions {
    final recs = _ruleBasedRecommendations;
    return _card([
      Row(
        children: [
          const Icon(Icons.eco_outlined, color: _green),
          const SizedBox(width: 6),
          Expanded(
            child: _stack([
              _title('Conservation Actions'),
              _text('Rule-based recommendations', 12, _muted),
            ], 2),
          ),
          TextButton(onPressed: () => go(2), child: const Text('Map')),
        ],
      ),
      FilledButton.icon(
        onPressed: _openPlan,
        icon: const Icon(Icons.tune_rounded),
        label: const Text('Personalize my plan'),
      ),
      if (recs.isEmpty)
        _text(_unavailableText, 14, _muted)
      else
        for (final rec in recs)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.check_circle_outline, size: 19, color: _green),
              const SizedBox(width: 8),
              Expanded(child: _text(rec, 14, _muted)),
            ],
          ),
    ]);
  }

  String get _userDisplayName {
    final user = _currentUser;
    if (user == null) return 'Guest User';
    final fullName = (user.userMetadata?['full_name'] ??
            user.userMetadata?['name'] ??
            '')
        .toString()
        .trim();
    if (fullName.isNotEmpty) return fullName;
    final email = (user.email ?? '').trim();
    return email.isNotEmpty ? email : 'AquaSense User';
  }

  String get _userInitials {
    if (_currentUser == null) return 'GU';
    final parts = _userDisplayName
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    final clean = _userDisplayName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    if (clean.length >= 2) {
      return clean.substring(0, 2).toUpperCase();
    }
    return clean.isNotEmpty ? clean[0].toUpperCase() : 'AS';
  }

  String get _userSubtitle {
    final user = _currentUser;
    if (user == null) {
      return '$_modeLabel • ${_selectedDistrict?.displayLabel ?? _unavailableText}';
    }
    final email = (user.email ?? '').trim();
    return email.isNotEmpty ? '$email • $_modeLabel' : 'Signed in • $_modeLabel';
  }

  Widget get profile => ListTile(
        leading: CircleAvatar(child: Text(_userInitials)),
        title: Text(_userDisplayName),
        subtitle: Text(_userSubtitle),
        onTap: () => details('Profile', _profileSheetContent),
      );

  Widget get _profileSheetContent {
    bool isSigningOut = false;
    String? authError;

    return StatefulBuilder(
      builder: (innerCtx, setInnerState) {
        final user = _currentUser;
        return _stack([
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Text(_userInitials)),
            title: Text(_userDisplayName),
            subtitle: Text(_userSubtitle),
            trailing:
                user != null ? _badge('Signed In', color: _green) : null,
          ),
          if (authError != null) _text(authError!, 12.5, _red),
          if (user == null)
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: _ink),
                    onPressed: () {
                      Navigator.pop(innerCtx);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SignInScreen(
                            authService: _authService,
                            repository: _repository,
                          ),
                        ),
                      );
                    },
                    child: const Text('Sign In'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.pop(innerCtx);
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CreateAccountScreen(
                            authService: _authService,
                            repository: _repository,
                          ),
                        ),
                      );
                    },
                    child: const Text('Create Account'),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              key: const Key('profile_logout_button'),
              style: OutlinedButton.styleFrom(
                foregroundColor: _red,
                side: BorderSide(color: _red.withAlpha(110)),
              ),
              onPressed: isSigningOut
                  ? null
                  : () async {
                      setInnerState(() {
                        isSigningOut = true;
                        authError = null;
                      });
                      try {
                        await _authService.signOut();
                        if (mounted) {
                          setState(() => _currentUser = null);
                        }
                        if (innerCtx.mounted) {
                          Navigator.pop(innerCtx);
                        }
                      } on AuthActionException catch (error) {
                        if (innerCtx.mounted) {
                          setInnerState(() {
                            isSigningOut = false;
                            authError = error.message;
                          });
                        }
                      } catch (_) {
                        if (innerCtx.mounted) {
                          setInnerState(() {
                            isSigningOut = false;
                            authError =
                                'Unable to sign out right now. Please try again.';
                          });
                        }
                      }
                    },
              icon: isSigningOut
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout, size: 18),
              label: Text(isSigningOut ? 'Logging Out...' : 'Log Out'),
            ),
        ], 12);
      },
    );
  }

  Widget get _settingsSheetContent => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return _stack([
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Demonstration Mode (Fallback)'),
              subtitle: const Text(
                'Off by default. Uses historical datasets (is_demo = false) when off, or demo records only (is_demo = true) when on.',
              ),
              value: _repository.isDemoMode,
              activeThumbColor: _sea,
              onChanged: (value) {
                setSheetState(() {});
                _toggleDemoMode(value);
                Navigator.pop(ctx);
              },
            ),
            const Divider(color: _line),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined, color: _sea),
              title: const Text('Selected District'),
              subtitle: Text(_selectedDistrict?.displayLabel ?? _unavailableText),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(ctx);
                _openDistrictSearch();
              },
            ),
          ], 8);
        },
      );

  void _openPdfReports({int initialTabIndex = 0}) {
    final v1Snapshot =
        (_v1PredictedLevelMBgl != null && _v1PredictionDistrict != null)
            ? V1PredictionSnapshot(
                predictedLevelMBgl: _v1PredictedLevelMBgl!,
                districtLabel: _v1PredictionDistrict!,
                month: _v1PredictionMonth,
                season: _v1PredictionSeason,
              )
            : null;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PdfReportScreen(
          repository: _repository,
          districts: _districts,
          userScope: _currentUser?.id ?? 'guest',
          initialDistrict: _selectedDistrict,
          initialHistory: _history,
          initialRainfall: _effectiveRainfallObservations,
          initialAnnualResource: _annualResource,
          initialForecasts: _forecastHistory,
          regionalRisks: _regionalRisks,
          activeV1Prediction: v1Snapshot,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  Widget get more => _card([
        ScarcityLauncher(rows: _regionalRisks, demo: _repository.isDemoMode),
        WhatIfLauncher(
          rows: _regionalRisks,
          selectedId: _selectedDistrict?.districtId,
          demo: _repository.isDemoMode,
        ),
        for (final m in [
          (Icons.water_drop_outlined, 'Rainfall Analysis', 0),
          (Icons.water, 'Groundwater Monitoring', 0),
          (Icons.warning_amber, 'Regional Groundwater Assessment', 2),
          (Icons.eco_outlined, 'Conservation Recommendations', 5),
          (Icons.analytics_outlined, 'Reports & Analytics', 6),
          (Icons.settings_outlined, 'Settings', 7),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(m.$1, color: _sea),
            title: Text(m.$2),
            trailing: const Icon(Icons.chevron_right),
            onTap: () {
              if (m.$3 < 4) {
                go(m.$3);
                return;
              }
              if (m.$3 == 5) {
                _openPlan();
                return;
              }
              if (m.$3 == 6) {
                final depthRec = _latestDepthRecord;
                final rainRec = _latestRainfallRecord;
                final resource = _annualResource;
                final currentSensor = _showMonthlySites ? _monthlySites.last : null;
            final depthText = currentSensor != null ? '${currentSensor.$2.toStringAsFixed(2)} m (provisional median, ${currentSensor.$1} 2026)' : depthRec?.depthMBgl != null
                    ? '${depthRec!.depthMBgl!.toStringAsFixed(2)} m BGL (${depthRec.quarterLabel()})'
                    : _unavailableText;
                final rainText = rainRec?.reportedMm != null
                    ? '${_formatNumber(rainRec!.reportedMm!, decimals: 1)} mm (${rainRec.quarterLabel()})'
                    : _unavailableText;
                final stageText = resource?.stageOfExtractionPct != null
                    ? '${resource!.stageOfExtractionPct!.toStringAsFixed(2)}% (${resource.displayCategory}, Ref. ${resource.referenceYear ?? 'N/A'})'
                    : _unavailableText;
                final wellsText = currentSensor != null ? '${currentSensor.$3} (sensors, ${currentSensor.$1} 2026)' : _latestWellRecord?.wellCount != null
                    ? '${_latestWellRecord!.wellCount} (${_latestWellRecord!.quarterLabel()})'
                    : _unavailableText;
                final forecastText = _latestForecast != null
                    ? '${_latestForecast!.riskCategory.label} (${_latestForecast!.targetQuarterLabel()})'
                    : _forecastPendingText;

                details(
                  m.$2,
                  SelectableText(
                    'AquaSense • $_modeLabel • ${_selectedDistrict?.displayLabel ?? _unavailableText}\n'
                    'Latest Depth: $depthText\n'
                    'Reported Rainfall: $rainText\n'
                    'Extraction Stage: $stageText\n'
                    'Monitoring Wells: $wellsText\n'
                    'ML Forecast: $forecastText',
                  ),
                );
                return;
              }
              details('Settings', _settingsSheetContent);
            },
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.picture_as_pdf_outlined, color: _sea),
          title: const Text('PDF Reports'),
          subtitle: const Text('Generate & preview district groundwater report'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _districts.isEmpty ? null : () => _openPdfReports(),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.folder_copy_outlined, color: _sea),
          title: const Text('My Reports'),
          subtitle: const Text('View, download, share & reopen saved PDFs'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openPdfReports(initialTabIndex: 1),
        ),
        profile,
      ]);

  Widget _errorCard(String message, VoidCallback onRetry) => _card([
        Row(
          children: [
            const Icon(Icons.error_outline, color: _red),
            const SizedBox(width: 8),
            Expanded(child: _title('Failed to Load Data')),
          ],
        ),
        _text(message, 14, _muted),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _sea),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ),
      ], border: _red.withAlpha(80));

  Widget _emptyStateCard() => _card([
        Row(
          children: [
            const Icon(Icons.water_drop_outlined, color: _sea),
            const SizedBox(width: 8),
            Expanded(child: _title('No Districts Available')),
          ],
        ),
        _text(
          'No district records were found in Supabase. Pull down or tap retry to check again.',
          14,
          _muted,
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => _loadInitialData(),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ),
      ]);

  Widget _loadingSkeleton() => _stack([
        _skeletonBox(height: 72),
        Row(
          children: [
            Expanded(child: _skeletonBox(height: 108)),
            const SizedBox(width: 12),
            Expanded(child: _skeletonBox(height: 108)),
          ],
        ),
        Row(
          children: [
            Expanded(child: _skeletonBox(height: 108)),
            const SizedBox(width: 12),
            Expanded(child: _skeletonBox(height: 108)),
          ],
        ),
        _skeletonBox(height: 210),
        _skeletonBox(height: 180),
      ], 12);

  Widget _skeletonBox({required double height}) => Container(
        height: height,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 12,
              width: 120,
              decoration: BoxDecoration(
                color: _line,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            if (height >= 70) ...[
              const SizedBox(height: 10),
              Container(
                height: 18,
                width: 80,
                decoration: BoxDecoration(
                  color: _line.withAlpha(180),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _buildPredictionSubTabBar() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: SegmentedButton<int>(
        segments: const [
          ButtonSegment<int>(
            value: 0,
            icon: Icon(Icons.water_drop_outlined, size: 18),
            label: Text('Groundwater'),
          ),
          ButtonSegment<int>(
            value: 1,
            icon: Icon(Icons.cloudy_snowing, size: 18),
            label: Text('Rainfall'),
          ),
        ],
        selected: {_predictionSubTab},
        showSelectedIcon: false,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return _sea;
            }
            return Colors.transparent;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return Colors.white;
            }
            return _ink;
          }),
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          ),
        ),
        onSelectionChanged: (selection) {
          if (selection.isNotEmpty) {
            setState(() => _predictionSubTab = selection.first);
          }
        },
      ),
    );
  }

  Widget _buildV1PredictionCard() {
    final derivedSeason = _seasonForMonth(_v1TargetMonth);
    final districtLabel = _selectedDistrict?.displayLabel ?? 'No district selected';

    InputDecoration inputDecoration({
      required String label,
      String? hint,
      required IconData icon,
    }) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: Icon(icon, color: _sea),
          filled: true,
          fillColor: const Color(0xfff8fafc),
          border: OutlineInputBorder(
            borderSide: const BorderSide(color: _line),
            borderRadius: BorderRadius.circular(10),
          ),
          enabledBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: _line),
            borderRadius: BorderRadius.circular(10),
          ),
          focusedBorder: OutlineInputBorder(
            borderSide: const BorderSide(color: _sea, width: 1.5),
            borderRadius: BorderRadius.circular(10),
          ),
        );

    return _card([
      Row(
        children: [
          Expanded(child: _title('Groundwater Level Forecast')),
          _badge('V2 + V1', color: _sea),
        ],
      ),
      _text(
        'View the district outlook or enter a recent reading for a manual estimate.',
        13,
        _muted,
      ),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xfff8fafc),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _line),
        ),
        child: Row(
          children: [
            const Icon(Icons.location_city_outlined, size: 18, color: _sea),
            const SizedBox(width: 8),
            Expanded(
              child: _text(
                'Selected district: $districtLabel',
                13,
                _ink,
                FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
      if (_selectedDistrict != null && !_repository.isDemoMode)
        AnnualOutlook(
          key: ValueKey(_selectedDistrict!.districtId),
          district: _selectedDistrict!.name.trim(),
        ),
      const Text('V1 • Manual prediction'),
      Form(
        key: _v1FormKey,
        child: _stack([
          DropdownButtonFormField<int>(
            initialValue: _v1TargetMonth,
            isExpanded: true,
            decoration: inputDecoration(
              label: 'Target month',
              icon: Icons.calendar_month_outlined,
            ),
            items: [
              for (int m = 1; m <= 12; m++)
                DropdownMenuItem<int>(
                  value: m,
                  child: Text('${_monthNames[m - 1]} ($m)'),
                ),
            ],
            onChanged: _isV1Predicting
                ? null
                : (month) {
                    if (month != null) {
                      setState(() => _v1TargetMonth = month);
                    }
                  },
          ),
          Row(
            children: [
              const Icon(Icons.wb_sunny_outlined, size: 16, color: _muted),
              const SizedBox(width: 6),
              _text('Derived season: $derivedSeason', 12, _muted, FontWeight.w600),
            ],
          ),
          TextFormField(
            controller: _v1PrevLevelController,
            enabled: !_isV1Predicting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: inputDecoration(
              label: 'Previous groundwater reading (m bgl)',
              hint: 'e.g. 7.65',
              icon: Icons.water_outlined,
            ),
            validator: (value) {
              final raw = (value ?? '').trim();
              if (raw.isEmpty) {
                return 'Enter the previous groundwater reading (m bgl).';
              }
              final parsed = double.tryParse(raw);
              if (parsed == null || !parsed.isFinite) {
                return 'Enter a valid numeric reading.';
              }
              if (parsed < 0) {
                return 'Reading cannot be negative.';
              }
              return null;
            },
          ),
          TextFormField(
            controller: _v1MonthsGapController,
            enabled: !_isV1Predicting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: inputDecoration(
              label: 'Months since previous reading',
              hint: 'e.g. 2',
              icon: Icons.schedule_outlined,
            ),
            validator: (value) {
              final raw = (value ?? '').trim();
              if (raw.isEmpty) {
                return 'Enter months since previous reading.';
              }
              final parsed = double.tryParse(raw);
              if (parsed == null || !parsed.isFinite) {
                return 'Enter a valid number of months.';
              }
              if (parsed <= 0) {
                return 'Months since previous reading must be greater than 0.';
              }
              return null;
            },
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _sea,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _isV1Predicting ? null : _submitV1Prediction,
            icon: _isV1Predicting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.auto_graph_outlined),
            label: Text(
              _isV1Predicting ? 'Predicting...' : 'Predict Groundwater Level',
            ),
          ),
        ], 10),
      ),
      if (_v1PredictionError != null && !_isV1Predicting)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _red.withAlpha(18),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _red.withAlpha(80)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, size: 18, color: _red),
              const SizedBox(width: 8),
              Expanded(child: _text(_v1PredictionError!, 13, _red)),
            ],
          ),
        ),
      if (_v1PredictedLevelMBgl != null &&
          !_isV1Predicting &&
          _v1PredictionError == null)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _light.withAlpha(90),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _sea.withAlpha(90)),
          ),
          child: _stack([
            Row(
              children: [
                const Icon(Icons.insights_outlined, size: 18, color: _sea),
                const SizedBox(width: 6),
                Expanded(
                  child: _text(
                    'AI Model Estimate — V1',
                    13,
                    _sea,
                    FontWeight.bold,
                  ),
                ),
                _badge('Model V1', color: _sea),
              ],
            ),
            _text(
              '${_v1PredictedLevelMBgl!.toStringAsFixed(2)} m bgl',
              24,
              _ink,
              FontWeight.bold,
            ),
            _text(
              'Predicted groundwater level in metres below ground level (m bgl)',
              12,
              _muted,
            ),
            _text(
              'District: ${_v1PredictionDistrict ?? districtLabel}',
              13,
              _ink,
              FontWeight.w600,
            ),
            _text(
              'Model version: V1'
              '${_v1PredictionMonth != null ? ' • ${_monthNames[_v1PredictionMonth! - 1]}' : ''}'
              '${_v1PredictionSeason != null ? ' ($_v1PredictionSeason)' : ''}',
              12,
              _muted,
            ),
          ], 6),
        ),
    ]);
  }

  Widget _projectedDepthCard() {
    final validForecasts = _forecastHistory
        .where((f) => f.targetQuarter != null && f.predictedDepthMBgl != null)
        .toList();

    return _card([
      Row(
        children: [
          Expanded(child: _title('Projected Depth (ML Forecast)')),
          if (validForecasts.isEmpty)
            _badge(_forecastPendingText, color: _grey),
        ],
      ),
      if (validForecasts.isEmpty)
        _text(
          '$_forecastPendingText — FastAPI ML forecast records will display here once published for this district.',
          14,
          _muted,
        )
      else ...[
        for (final f in validForecasts)
          Row(
            children: [
              Expanded(
                child: _text(
                  '${f.targetQuarterLabel()}   ${f.predictedDepthMBgl!.toStringAsFixed(2)} m BGL',
                ),
              ),
              _badge(
                f.riskCategory.label,
                color: _riskColor(f.riskCategory),
              ),
            ],
          ),
        if (_latestForecast?.asOf != null ||
            (_latestForecast?.modelVersion ?? '').trim().isNotEmpty)
          _text(
            [
              if (_latestForecast?.asOf != null)
                'As of ${_latestForecast!.asOf!.toIso8601String().split('T').first}',
              if ((_latestForecast?.modelVersion ?? '').trim().isNotEmpty)
                'Model ${_latestForecast!.modelVersion!.trim()}',
            ].join(' • '),
            12,
            _muted,
          ),
      ],
    ]);
  }

  List<Widget> _buildBodyContent() {
    if (_isInitialLoading) {
      return [
        const LinearProgressIndicator(
          minHeight: 3,
          color: _sea,
          backgroundColor: _light,
        ),
        _loadingSkeleton(),
      ];
    }

    if (_initialError != null) {
      return [_errorCard(_initialError!, () => _loadInitialData())];
    }

    if (_districts.isEmpty) {
      return [_emptyStateCard()];
    }

    if (tab == 3) {
      return [more];
    }

    return [
      region,
      if (tab == 1) _buildPredictionSubTabBar(),
      if (_isDistrictLoading)
        const LinearProgressIndicator(
          minHeight: 3,
          color: _sea,
          backgroundColor: _light,
        ),
      if (_districtError != null)
        _errorCard(
          _districtError!,
          () {
            if (_selectedDistrict != null) {
              _loadDistrictDetails(_selectedDistrict!.districtId);
            }
          },
        )
      else ...[
        if (tab == 0) ...[
          metrics,
          extractionAssessment,
          chart(false),
          chart(true),
          regional,
          actions,
        ],
        if (tab == 1 && _predictionSubTab == 0) ...[
          _buildV1PredictionCard(),
          chart(false),
          actions,
        ],
        if (tab == 1 && _predictionSubTab == 1 && _selectedDistrict != null)
          DeviceRain(
            key: ValueKey(_selectedDistrict!.districtId),
            id: _selectedDistrict!.districtId,
            name: _selectedDistrict!.name,
          ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning!'
        : hour < 17
            ? 'Good afternoon!'
            : 'Good evening!';
    final pages = ['Home', 'Predictions', 'Map', 'More'];
    final icons = [
      Icons.dashboard_outlined,
      Icons.psychology_outlined,
      Icons.map_outlined,
      Icons.menu,
    ];

    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: _sea,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: AquaSenseTheme.background,
        dividerColor: _line,
      ),
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          centerTitle: false,
          automaticallyImplyLeading: false,
          title: Row(
            children: [
              const CircleAvatar(
                radius: 17,
                backgroundColor: _ink,
                child: Icon(Icons.water_drop_outlined, color: _sky, size: 21),
              ),
              const SizedBox(width: 8),
              Flexible(child: FittedBox(child: _title('AquaSense'))),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh data',
              onPressed: _isInitialLoading ? null : () => _onRefresh(),
              icon: const Icon(Icons.refresh),
            ),
            IconButton(
              tooltip: 'View status',
              onPressed: () {
                setState(() => unread = false);
                details(
                  _repository.isDemoMode
                      ? 'Demo Assessment Status'
                      : 'District Assessment Status',
                  _stack([extractionAssessment, risk], 12),
                );
              },
              icon: Badge(
                isLabelVisible: unread,
                child: const Icon(Icons.notifications_none),
              ),
            ),
            IconButton(
              tooltip: _currentUser == null ? 'Guest profile' : 'Account profile',
              onPressed: () => details('Profile', _profileSheetContent),
              icon: CircleAvatar(
                radius: 17,
                backgroundColor: _light,
                child: Text(
                  _userInitials,
                  style: const TextStyle(fontSize: 12, color: _ink),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: SafeArea(
          child: tab == 2 && !_isInitialLoading && _initialError == null && _districts.isNotEmpty
              ? AquaDistrictMap(
                  rows: _regionalRisks,
                  mode: _modeLabel,
                  onAnalytics: (district) {
                    _selectDistrict(district);
                    go(0);
                  },
                )
              : RefreshIndicator(
            onRefresh: _onRefresh,
            color: _sea,
            child: SingleChildScrollView(
              controller: scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 580),
                  child: _stack([
                    Row(
                      children: [
                        Expanded(
                          child: _text(
                            tab == 0
                                ? greeting
                                : tab == 3
                                    ? 'More Modules'
                                    : pages[tab],
                            26,
                            _ink,
                            FontWeight.bold,
                          ),
                        ),
                        _badge(_modeLabel, color: _modeColor),
                      ],
                    ),
                    if (tab == 0)
                      _text(
                        'Maharashtra groundwater intelligence overview.',
                        14,
                        _muted,
                      ),
                    _demoBanner,
                    ..._buildBodyContent(),
                  ], 16),
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xffd6f6ff),
          selectedIndex: tab,
          onDestinationSelected: go,
          destinations: [
            for (int i = 0; i < pages.length; i++)
              NavigationDestination(icon: Icon(icons[i]), label: pages[i]),
          ],
        ),
      ),
    );
  }
}

class _RainfallPlot extends CustomPainter {
  final List<RainfallObserved> observations;
  const _RainfallPlot(this.observations);

  @override
  bool shouldRepaint(_RainfallPlot old) => old.observations != observations;

  @override
  void paint(Canvas canvas, Size size) {
    final withQuarter = observations
        .where((e) => e.quarterStart != null && e.reportedMm != null)
        .toList();
    if (withQuarter.isEmpty) return;

    final minQ = ModelParsing.quarterIndex(withQuarter.first.quarterStart)!;
    final maxQ = ModelParsing.quarterIndex(withQuarter.last.quarterStart)!;
    final totalSlots = math.max(1, maxQ - minQ + 1);

    final byQuarterIndex = <int, RainfallObserved>{
      for (final obs in withQuarter)
        ModelParsing.quarterIndex(obs.quarterStart)!: obs,
    };

    final w = size.width;
    final h = size.height - 22;
    final pen = Paint()..color = _line;

    void drawLabel(String s, double x, double y) {
      final t = TextPainter(
        text: TextSpan(
          text: s,
          style: const TextStyle(fontSize: 10, color: _muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(x - t.width / 2, y - 6));
      t.dispose();
    }

    final values = withQuarter.map((e) => e.reportedMm!).toList();
    final maxVal = math.max(values.reduce(math.max), 1.0);
    final labelStep = totalSlots > 8 ? (totalSlots / 6).ceil() : 1;
    final barWidth = math.min(20.0, math.max(4.0, (w / totalSlots) * 0.55));

    for (int slot = 0; slot < totalSlots; slot++) {
      final qIdx = minQ + slot;
      final obs = byQuarterIndex[qIdx];
      final x = w * (slot + 0.5) / totalSlots;

      if (obs != null && obs.reportedMm != null) {
        final barHeight = (h - 10) * (obs.reportedMm! / maxVal);
        final isPartial = obs.hasIncompleteCoverage;
        final rect = RRect.fromRectAndRadius(
          Rect.fromLTWH(x - barWidth / 2, h - barHeight, barWidth, barHeight),
          const Radius.circular(3),
        );
        canvas.drawRRect(
          rect,
          pen
            ..style = PaintingStyle.fill
            ..color = isPartial ? _orange.withAlpha(200) : _sea,
        );
      }

      if (slot % labelStep == 0 || slot == totalSlots - 1) {
        final year = qIdx ~/ 4;
        final quarter = (qIdx % 4) + 1;
        final yy = (year % 100).toString().padLeft(2, '0');
        drawLabel("Q$quarter '$yy", x, h + 12);
      }
    }

    if (values.length >= 2) {
      final mean = values.reduce((a, b) => a + b) / values.length;
      final avgY = h - ((h - 10) * (mean / maxVal));
      pen
        ..style = PaintingStyle.stroke
        ..color = _muted
        ..strokeWidth = 1.4;
      const dashCount = 16;
      for (int k = 0; k < dashCount; k++) {
        final x1 = w * (k / dashCount);
        final x2 = w * ((k + 0.55) / dashCount);
        canvas.drawLine(Offset(x1, avgY), Offset(x2, avgY), pen);
      }
    }

    canvas.drawLine(
      Offset(0, h),
      Offset(w, h),
      pen
        ..style = PaintingStyle.stroke
        ..color = _line
        ..strokeWidth = 1,
    );
  }
}

class _GroundwaterPlot extends CustomPainter {
  final List<WaterHistory> history;
  final List<Forecast> forecasts;

  const _GroundwaterPlot(this.history, this.forecasts);

  @override
  bool shouldRepaint(_GroundwaterPlot old) =>
      old.history != history || old.forecasts != forecasts;

  @override
  void paint(Canvas canvas, Size size) {
    final points = <({
      String label,
      double depth,
      bool isPredicted,
      int quarterIdx,
    })>[
      for (final h in history)
        if (h.quarterStart != null && h.depthMBgl != null)
          (
            label: h.quarterLabel(shortYear: true),
            depth: h.depthMBgl!,
            isPredicted: false,
            quarterIdx: ModelParsing.quarterIndex(h.quarterStart)!,
          ),
      for (final f in forecasts)
        if (f.targetQuarter != null && f.predictedDepthMBgl != null)
          (
            label: '${f.targetQuarterLabel(shortYear: true)}*',
            depth: f.predictedDepthMBgl!,
            isPredicted: true,
            quarterIdx: ModelParsing.quarterIndex(f.targetQuarter)!,
          ),
    ];

    if (points.isEmpty) return;

    final minQuarterIdx = points.map((p) => p.quarterIdx).reduce(math.min);
    final maxQuarterIdx = points.map((p) => p.quarterIdx).reduce(math.max);
    final quarterSpan = math.max(1, maxQuarterIdx - minQuarterIdx);

    final w = size.width;
    final h = size.height - 22;
    final pen = Paint()..color = _line;

    void drawLabel(String s, double x, double y) {
      final t = TextPainter(
        text: TextSpan(
          text: s,
          style: const TextStyle(fontSize: 10, color: _muted),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(x - t.width / 2, y - 6));
      t.dispose();
    }

    final depths = points.map((p) => p.depth).toList();
    final minDepth = depths.reduce(math.min);
    final maxDepth = depths.reduce(math.max);
    final top = (minDepth - 0.5).floorToDouble();
    final bottom = math.max((maxDepth + 0.5).ceilToDouble(), top + 2.0);
    final span = bottom - top;

    double xForQuarter(int qIdx) {
      if (minQuarterIdx == maxQuarterIdx) return (36 + w - 14) / 2;
      return 36 + (w - 50) * (qIdx - minQuarterIdx) / quarterSpan;
    }

    double yFor(double depth) => 8 + (h - 10) * (depth - top) / span;

    final firstPredictedIndex = points.indexWhere((p) => p.isPredicted);
    if (firstPredictedIndex != -1) {
      final bandStart = firstPredictedIndex > 0
          ? xForQuarter(points[firstPredictedIndex - 1].quarterIdx)
          : 30.0;
      canvas.drawRect(
        Rect.fromLTRB(bandStart, 0, w, h),
        pen..color = const Color(0x66d6f6ff),
      );
    }

    const gridLines = 3;
    for (int i = 0; i <= gridLines; i++) {
      final val = top + (span * i / gridLines);
      final yy = yFor(val);
      drawLabel('${val.toStringAsFixed(1)}m', 16, yy);
      canvas.drawLine(
        Offset(32, yy),
        Offset(w, yy),
        pen
          ..color = _line
          ..strokeWidth = 1,
      );
    }

    Offset pointOffset(int i) =>
        Offset(xForQuarter(points[i].quarterIdx), yFor(points[i].depth));

    final labelStep = points.length > 7 ? (points.length / 5).ceil() : 1;

    for (int i = 0; i < points.length; i++) {
      if (i % labelStep == 0 || i == points.length - 1) {
        drawLabel(points[i].label, xForQuarter(points[i].quarterIdx), h + 12);
      }
      if (i == 0) continue;

      final prev = points[i - 1];
      final curr = points[i];

      // Preserve gaps between missing historical measurements.
      if (!curr.isPredicted &&
          !prev.isPredicted &&
          (history.length < 3 || history.any((h)=>(h.wellCount??0)<3) || curr.quarterIdx - prev.quarterIdx > 1)) {
        continue;
      }

      final a = pointOffset(i - 1);
      final b = pointOffset(i);
      final isPredictedSegment = curr.isPredicted;

      pen
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = isPredictedSegment ? _sky : _sea;

      if (!isPredictedSegment) {
        canvas.drawLine(a, b, pen);
      } else {
        for (int k = 0; k < 5; k++) {
          canvas.drawLine(
            a + (b - a) * (k / 5),
            a + (b - a) * ((k + 0.55) / 5),
            pen,
          );
        }
      }
    }

    for (int i = 0; i < points.length; i++) {
      final center = pointOffset(i);
      canvas.drawCircle(center, 4.2, pen..color = Colors.white);
      canvas.drawCircle(
        center,
        2.8,
        pen..color = points[i].isPredicted ? _sky : _ink,
      );
    }
  }
}
