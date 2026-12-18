import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'core/config/env.dart';
import 'models/district_model.dart';
import 'models/forecast_model.dart';
import 'models/water_history_model.dart';
import 'repositories/groundwater_repository.dart';
import 'services/groundwater_api_service.dart';

const _ink = Color(0xff102a43),
    _sea = Color(0xff168aad),
    _sky = Color(0xff48cae4),
    _line = Color(0xffdce5ef),
    _muted = Color(0xff505f76),
    _green = Color(0xff006a60),
    _yellow = Color(0xffca8a04),
    _orange = Color(0xffea580c),
    _red = Color(0xffba1a1a),
    _grey = Color(0xff64748b),
    _light = Color(0xffd1e4ff);

const _unavailableText = 'Data unavailable';

Color _riskColor(RiskCategory category) {
  switch (category) {
    case RiskCategory.low:
      return _green;
    case RiskCategory.moderate:
      return _yellow;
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
      child: _stack(items),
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
  });

  /// Optional callback to open an external GIS page with the selected district name.
  final ValueChanged<String>? onMap;

  /// Optional repository override for testing.
  final GroundwaterRepository? repository;

  @override
  State<AquaSenseDashboard> createState() => _DashboardState();
}

class _DashboardState extends State<AquaSenseDashboard> {
  late final GroundwaterRepository _repository;
  final ScrollController scroll = ScrollController();

  int tab = 0;
  bool unread = true;

  bool _isInitialLoading = true;
  bool _isDistrictLoading = false;
  String? _initialError;
  String? _districtError;

  List<District> _districts = const [];
  District? _selectedDistrict;
  List<WaterHistory> _history = const [];
  Forecast? _latestForecast;
  List<Forecast> _forecastHistory = const [];
  List<RegionalRisk> _regionalRisks = const [];

  int _districtRequestSeq = 0;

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
    _loadInitialData();
  }

  @override
  void dispose() {
    scroll.dispose();
    _v1PrevLevelController.dispose();
    _v1MonthsGapController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData({bool showLoader = true}) async {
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

      if (!mounted) return;

      final districts = results[0] as List<District>;
      final regionalRisks = results[1] as List<RegionalRisk>;

      District? nextSelected;
      if (districts.isNotEmpty) {
        final previousId = _selectedDistrict?.districtId;
        nextSelected = districts.firstWhere(
          (d) => d.districtId == previousId,
          orElse: () => districts.first,
        );
      }

      setState(() {
        _districts = districts;
        _regionalRisks = regionalRisks;
        _selectedDistrict = nextSelected;
        _isInitialLoading = false;
        _initialError = null;
        if (nextSelected == null) {
          _history = const [];
          _latestForecast = null;
          _forecastHistory = const [];
          _districtError = null;
        }
      });

      if (nextSelected != null) {
        await _loadDistrictDetails(nextSelected.districtId);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isInitialLoading = false;
        _initialError = _formatError(error);
      });
    }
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
        _repository.getLatestForecast(districtId),
        _repository.getForecastHistory(districtId),
      ]);

      if (!mounted || requestSeq != _districtRequestSeq) return;

      final history = List<WaterHistory>.from(results[0] as List<WaterHistory>)
        ..sort((a, b) {
          final ad = a.quarterStart;
          final bd = b.quarterStart;
          if (ad == null && bd == null) return 0;
          if (ad == null) return 1;
          if (bd == null) return -1;
          return ad.compareTo(bd);
        });
      final latestForecast = results[1] as Forecast?;
      final forecastHistory =
          _deduplicateForecasts(results[2] as List<Forecast>);

      setState(() {
        _history = history;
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
      return 'Prediction request timed out. Please verify the backend is reachable and try again.';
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
      final predictedLevel = await GroundwaterApiService.predict(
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

  void go(int i) {
    if (i == 3 && widget.onMap != null && _selectedDistrict != null) {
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

  WaterHistory? get _latestHistory {
    for (int i = _history.length - 1; i >= 0; i--) {
      if (_history[i].quarterStart != null) return _history[i];
    }
    return _history.isNotEmpty ? _history.last : null;
  }

  WaterHistory? get _previousHistory {
    if (_history.length < 2) return null;
    return _history[_history.length - 2];
  }

  /// Calculates annual depletion rate (m/year) only when >= 2 chronological
  /// depth measurements exist across a non-zero date span.
  double? get _depletionRatePerYear {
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
    return DropdownButtonFormField<District>(
      key: ValueKey(_selectedDistrict?.districtId ?? 'none'),
      initialValue: _selectedDistrict,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'District / Region',
        prefixIcon: const Icon(Icons.location_on_outlined, color: _sea),
        filled: true,
        fillColor: Colors.white,
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: _line),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      items: [
        for (final district in _districts)
          DropdownMenuItem(
            value: district,
            child: Text(
              district.displayLabel,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (district) {
        if (district != null) {
          _selectDistrict(district);
        }
      },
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

  Widget get metrics {
    final latest = _latestHistory;
    final previous = _previousHistory;

    final depth = latest?.depthMBgl;
    final prevDepth = previous?.depthMBgl;
    String depthValue = _unavailableText;
    String depthHint = 'No historical depth records';
    Color depthColor = _grey;
    if (depth != null) {
      depthValue = '${depth.toStringAsFixed(1)} m';
      if (prevDepth != null) {
        final delta = depth - prevDepth;
        if (delta > 0.05) {
          depthHint = '+${delta.toStringAsFixed(1)} m vs prev quarter';
          depthColor = _red;
        } else if (delta < -0.05) {
          depthHint = '${delta.toStringAsFixed(1)} m (recovering)';
          depthColor = _green;
        } else {
          depthHint = 'Stable vs prev quarter';
          depthColor = _muted;
        }
      } else {
        depthHint = 'Quarter: ${latest!.quarterLabel()}';
        depthColor = _muted;
      }
    }

    final rain = latest?.rainfallMm;
    String rainValue = _unavailableText;
    String rainHint = 'No rainfall records';
    Color rainColor = _grey;
    if (rain != null) {
      rainValue = '${_formatNumber(rain, decimals: 0)} mm';
      final rainHistory =
          _history.map((h) => h.rainfallMm).whereType<double>().toList();
      if (rainHistory.length >= 2) {
        final avg = rainHistory.reduce((a, b) => a + b) / rainHistory.length;
        if (avg > 0) {
          final pct = ((rain - avg) / avg) * 100;
          rainHint =
              '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}% vs period avg';
          rainColor = pct < -10
              ? _orange
              : pct < 0
                  ? _yellow
                  : _green;
        } else {
          rainHint = 'Quarter: ${latest!.quarterLabel()}';
          rainColor = _muted;
        }
      } else {
        rainHint = 'Quarter: ${latest!.quarterLabel()}';
        rainColor = _muted;
      }
    }

    final consumption = latest?.consumptionMld;
    final prevConsumption = previous?.consumptionMld;
    String consumptionValue = _unavailableText;
    String consumptionHint = 'No consumption records';
    Color consumptionColor = _grey;
    if (consumption != null) {
      consumptionValue = '${_formatNumber(consumption, decimals: 0)} ML/day';
      if (prevConsumption != null && prevConsumption > 0) {
        final pct = ((consumption - prevConsumption) / prevConsumption) * 100;
        consumptionHint =
            '${pct >= 0 ? '+' : ''}${pct.toStringAsFixed(1)}% vs prev quarter';
        consumptionColor = pct > 0 ? _red : _green;
      } else if ((latest?.source ?? '').trim().isNotEmpty) {
        consumptionHint = 'Source: ${latest!.source!.trim()}';
        consumptionColor = _muted;
      } else {
        consumptionHint = 'Quarter: ${latest!.quarterLabel()}';
        consumptionColor = _muted;
      }
    }

    final rate = _depletionRatePerYear;
    String rateValue = _unavailableText;
    String rateHint = 'Insufficient historical data';
    Color rateColor = _grey;
    if (rate != null) {
      rateValue = '${rate.toStringAsFixed(2)} m/year';
      if (rate > 0.05) {
        rateHint = 'Annual depth increase';
        rateColor = _orange;
      } else if (rate < -0.05) {
        rateHint = 'Annual water recovery';
        rateColor = _green;
      } else {
        rateHint = 'Stable annual trend';
        rateColor = _green;
      }
    }

    final items = [
      metric('Groundwater Level', depthValue, depthHint, depthColor),
      metric('Quarterly Rainfall', rainValue, rainHint, rainColor),
      metric(
        'Water Consumption',
        consumptionValue,
        consumptionHint,
        consumptionColor,
      ),
      metric('Depletion Rate', rateValue, rateHint, rateColor),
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

  Widget get risk {
    final forecast = _latestForecast;
    final category = forecast?.riskCategory ?? RiskCategory.unknown;
    final districtName = _selectedDistrict?.name ?? 'District';
    final quarterInfo = forecast?.targetQuarter != null
        ? 'Target ${forecast!.targetQuarterLabel()}'
        : 'No forecast quarter';
    final scoreInfo = forecast?.riskScore != null
        ? 'Risk score: ${forecast!.riskScore}/100'
        : 'Risk score: $_unavailableText';

    return _card([
      Row(
        children: [
          Expanded(
            child: _stack([
              _text('Water Scarcity Risk', 15, _ink, FontWeight.bold),
              _text('$districtName • $quarterInfo • $scoreInfo', 12, _muted),
            ], 3),
          ),
          _badge(category.label, color: _riskColor(category)),
        ],
      ),
    ]);
  }

  Widget chart(bool rain) {
    final title = rain ? 'Rainfall Overview' : 'Groundwater Trends';
    if (rain) {
      final rainHistory = _history
          .where((h) => h.quarterStart != null && h.rainfallMm != null)
          .toList();

      return _card([
        Row(
          children: [
            Expanded(child: _title(title)),
            _badge(
              rainHistory.isEmpty ? 'No Data' : '${rainHistory.length}Q',
              color: rainHistory.isEmpty ? _grey : _sea,
            ),
          ],
        ),
        _text('Quarterly rainfall measurements (mm)', 13, _muted),
        if (rainHistory.isEmpty)
          _emptyChartBox('No quarterly rainfall measurements available.')
        else ...[
          Semantics(
            label:
                'Quarterly rainfall across ${rainHistory.length} quarters for ${_selectedDistrict?.name ?? 'district'}',
            child: AspectRatio(
              aspectRatio: 2.3,
              child: CustomPaint(
                painter: _RainfallPlot(rainHistory),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 18,
            children: [
              _text('■ Quarterly rainfall', 12, _sea),
              if (rainHistory.length >= 2) _text('┄ Period average', 12, _muted),
            ],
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

    return _card([
      Row(
        children: [
          Expanded(child: _title(title)),
          _badge(
            hasData ? '${totalQuarters}Q' : 'No Data',
            color: hasData ? _sea : _grey,
          ),
        ],
      ),
      _text(
        'Measured vs predicted quarterly depth (metres below ground)',
        13,
        _muted,
      ),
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
          spacing: 18,
          children: [
            if (depthHistory.isNotEmpty) _text('━ Historical', 12, _sea),
            if (predictedPoints.isNotEmpty) _text('┄ Predicted', 12, _muted),
          ],
        ),
      ],
    ]);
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

  Widget get regional => _card([
        Row(
          children: [
            Expanded(child: _title('Regional Risk')),
            if (tab != 3)
              TextButton(onPressed: () => go(3), child: const Text('See all')),
          ],
        ),
        if (_regionalRisks.isEmpty)
          _text(_unavailableText, 13, _muted)
        else
          for (final item in _regionalRisks) ...[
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
                        _text(item.district.displayLabel),
                        _text(_regionalSubtitle(item), 12, _muted),
                      ], 3),
                    ),
                    const SizedBox(width: 8),
                    _badge(
                      item.riskCategory.label,
                      color: _riskColor(item.riskCategory),
                    ),
                  ],
                ),
              ),
            ),
          ],
      ]);

  String _regionalSubtitle(RegionalRisk item) {
    final depth = item.latestHistory?.depthMBgl;
    final rain = item.latestHistory?.rainfallMm;
    final score = item.latestForecast?.riskScore;
    final depthStr =
        depth != null ? '${depth.toStringAsFixed(1)} mbgl' : 'Depth N/A';
    final rainStr =
        rain != null ? '${rain.toStringAsFixed(0)} mm rain' : 'Rain N/A';
    if (score != null) {
      return '$depthStr • $rainStr • Score $score';
    }
    return '$depthStr • $rainStr';
  }

  Widget get insight {
    final forecast = _latestForecast;
    final recommendation = forecast?.recommendation?.trim();
    final hasRecommendation =
        recommendation != null && recommendation.isNotEmpty;

    String summary;
    if (hasRecommendation) {
      summary = recommendation;
    } else if (_latestHistory != null || forecast != null) {
      final districtName = _selectedDistrict?.name ?? 'This district';
      final riskLabel = (forecast?.riskCategory ?? RiskCategory.unknown).label;
      final depthStr = _latestHistory?.depthMBgl != null
          ? '${_latestHistory!.depthMBgl!.toStringAsFixed(1)} m below ground'
          : _unavailableText;
      summary =
          '$districtName latest depth: $depthStr. Current scarcity risk: $riskLabel.';
    } else {
      summary = _unavailableText;
    }

    return _card([
      Row(
        children: [
          const Icon(Icons.psychology_outlined, color: _green),
          const SizedBox(width: 8),
          Expanded(child: _title('Forecast Insights')),
          if ((forecast?.modelVersion ?? '').trim().isNotEmpty)
            _text(forecast!.modelVersion!.trim(), 11, _muted),
        ],
      ),
      _text(summary, 14, _muted),
      if (tab != 2)
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _ink),
          onPressed: () => go(2),
          icon: const Icon(Icons.arrow_forward),
          label: const Text('View Detailed Analysis'),
        ),
    ], border: const Color(0xff90d3ca));
  }

  List<String> get _recommendationsList {
    final raw = _latestForecast?.recommendation?.trim() ?? '';
    if (raw.isEmpty) return const [];
    final parts = raw
        .split(RegExp(r'\n+|;\s*'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return parts.isEmpty ? [raw] : parts;
  }

  Widget get actions {
    final recs = _recommendationsList;
    return _card([
      Row(
        children: [
          const Icon(Icons.eco_outlined, color: _green),
          const SizedBox(width: 6),
          Expanded(child: _title('Conservation Actions')),
          TextButton(onPressed: () => go(3), child: const Text('Risk Map')),
        ],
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

  Widget get profile => ListTile(
        leading: const CircleAvatar(child: Text('GU')),
        title: const Text('Guest User'),
        subtitle: Text(
          '${_repository.isDemoMode ? 'Demo Data' : 'Live Data'} • ${_selectedDistrict?.displayLabel ?? _unavailableText}',
        ),
      );

  Widget get more => _card([
        for (final m in [
          (Icons.water_drop_outlined, 'Rainfall Analysis', 1),
          (Icons.water, 'Water Consumption', 1),
          (Icons.warning_amber, 'Risk Assessment', 3),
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
              if (m.$3 < 5) {
                go(m.$3);
                return;
              }
              if (m.$3 == 5) {
                details(m.$2, actions);
                return;
              }
              if (m.$3 == 6) {
                final latest = _latestHistory;
                final forecast = _latestForecast;
                final depthText = latest?.depthMBgl != null
                    ? '${latest!.depthMBgl!.toStringAsFixed(1)} m below ground'
                    : _unavailableText;
                final rainText = latest?.rainfallMm != null
                    ? '${_formatNumber(latest!.rainfallMm!, decimals: 0)} mm'
                    : _unavailableText;
                final demandText = latest?.consumptionMld != null
                    ? '${_formatNumber(latest!.consumptionMld!, decimals: 0)} ML/day'
                    : _unavailableText;
                final riskText =
                    (forecast?.riskCategory ?? RiskCategory.unknown).label;
                final modeText =
                    _repository.isDemoMode ? 'Demo Data' : 'Live Data';

                details(
                  m.$2,
                  SelectableText(
                    'AquaSense • $modeText • ${_selectedDistrict?.displayLabel ?? _unavailableText}\n'
                    'Depth: $depthText\n'
                    'Rainfall: $rainText\n'
                    'Demand: $demandText\n'
                    'Risk: $riskText',
                  ),
                );
                return;
              }
              details(
                'Choose district',
                _districts.isEmpty
                    ? _text(_unavailableText, 14, _muted)
                    : _stack([
                        for (final district in _districts)
                          ListTile(
                            title: Text(district.displayLabel),
                            selected: district == _selectedDistrict,
                            onTap: () {
                              _selectDistrict(district);
                              Navigator.pop(context);
                            },
                          ),
                      ]),
              );
            },
          ),
        profile,
      ]);

  Widget get mapPanel {
    final withCoords = _regionalRisks
        .where(
          (r) =>
              r.district.latitude != null && r.district.longitude != null,
        )
        .toList();
    final withoutCoords = _regionalRisks
        .where(
          (r) =>
              r.district.latitude == null || r.district.longitude == null,
        )
        .toList();

    return _card([
      _title('Regional overview'),
      _text(
        'Database coordinates • Tap a district to inspect',
        12,
        _muted,
      ),
      if (_regionalRisks.isEmpty)
        _emptyChartBox('No regional district records available.')
      else ...[
        if (withCoords.isNotEmpty)
          Container(
            height: 218,
            decoration: BoxDecoration(
              color: const Color(0xffe6f6f4),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              children: _buildCoordinateMarkers(withCoords),
            ),
          ),
        if (withoutCoords.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in withoutCoords)
                ActionChip(
                  avatar: Icon(
                    Icons.place,
                    color: _riskColor(item.riskCategory),
                  ),
                  label: Text(item.district.name),
                  onPressed: () {
                    _selectDistrict(item.district);
                    go(0);
                  },
                ),
            ],
          ),
      ],
    ]);
  }

  List<Widget> _buildCoordinateMarkers(List<RegionalRisk> items) {
    final lats = items.map((e) => e.district.latitude!).toList();
    final lngs = items.map((e) => e.district.longitude!).toList();
    final minLat = lats.reduce(math.min);
    final maxLat = lats.reduce(math.max);
    final minLng = lngs.reduce(math.min);
    final maxLng = lngs.reduce(math.max);
    final latSpan = maxLat - minLat;
    final lngSpan = maxLng - minLng;

    return [
      for (final item in items)
        Align(
          alignment: Alignment(
            lngSpan == 0
                ? 0
                : (((item.district.longitude! - minLng) / lngSpan) * 1.4 - 0.7)
                    .clamp(-0.8, 0.8),
            latSpan == 0
                ? 0
                : (0.7 - ((item.district.latitude! - minLat) / latSpan) * 1.4)
                    .clamp(-0.8, 0.8),
          ),
          child: ActionChip(
            avatar: Icon(
              Icons.place,
              color: _riskColor(item.riskCategory),
            ),
            label: Text(item.district.name),
            onPressed: () {
              _selectDistrict(item.district);
              go(0);
            },
          ),
        ),
    ];
  }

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
          _badge('AI Model Estimate — V1', color: _sea),
        ],
      ),
      _text(
        'Enter the most recent observed groundwater depth and observation gap to estimate groundwater level (m bgl).',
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
              child: _text('Selected district: $districtLabel', 13, _ink, FontWeight.w600),
            ),
          ],
        ),
      ),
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
            label: Text(_isV1Predicting ? 'Predicting...' : 'Predict Groundwater Level'),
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
      _title('Projected depth'),
      if (validForecasts.isEmpty)
        _text(_unavailableText, 14, _muted)
      else ...[
        for (final f in validForecasts)
          Row(
            children: [
              Expanded(
                child: _text(
                  '${f.targetQuarterLabel()}   ${f.predictedDepthMBgl!.toStringAsFixed(1)} m below ground',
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
        const SizedBox(height: 64),
        const Center(child: CircularProgressIndicator()),
        Center(child: _text('Loading districts and groundwater data...', 14, _muted)),
      ];
    }

    if (_initialError != null) {
      return [_errorCard(_initialError!, () => _loadInitialData())];
    }

    if (_districts.isEmpty) {
      return [_emptyStateCard()];
    }

    if (tab == 4) {
      return [more];
    }

    return [
      region,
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
          risk,
          chart(false),
          chart(true),
          regional,
          insight,
          actions,
        ],
        if (tab == 1) ...[chart(true), metrics, chart(false)],
        if (tab == 2) ...[
          _buildV1PredictionCard(),
          risk,
          chart(false),
          insight,
          _projectedDepthCard(),
          actions,
        ],
        if (tab == 3) ...[mapPanel, risk, regional],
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
    final pages = ['Home', 'Monitor', 'Predictions', 'Map', 'More'];
    final icons = [
      Icons.dashboard_outlined,
      Icons.water_drop_outlined,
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
        scaffoldBackgroundColor: const Color(0xfff4f8fb),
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
              tooltip: 'View notifications',
              onPressed: () {
                setState(() => unread = false);
                details(
                  _repository.isDemoMode ? 'Demo Risk Alert' : 'Risk Alert',
                  risk,
                );
              },
              icon: Badge(
                isLabelVisible: unread,
                child: const Icon(Icons.notifications_none),
              ),
            ),
            IconButton(
              tooltip: 'Guest profile',
              onPressed: () => details('Profile', profile),
              icon: const CircleAvatar(
                radius: 17,
                backgroundColor: _light,
                child: Text('GU', style: TextStyle(fontSize: 12, color: _ink)),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ),
        body: SafeArea(
          child: RefreshIndicator(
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
                                : tab == 4
                                    ? 'More Modules'
                                    : pages[tab],
                            26,
                            _ink,
                            FontWeight.bold,
                          ),
                        ),
                        _badge(
                          _repository.isDemoMode ? 'Demo Data' : 'Live Data',
                          color: _repository.isDemoMode ? _sea : _green,
                        ),
                      ],
                    ),
                    if (tab == 0)
                      _text(
                        'Your groundwater intelligence overview.',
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
            for (int i = 0; i < 5; i++)
              NavigationDestination(icon: Icon(icons[i]), label: pages[i]),
          ],
        ),
      ),
    );
  }
}

class _RainfallPlot extends CustomPainter {
  final List<WaterHistory> history;
  const _RainfallPlot(this.history);

  @override
  bool shouldRepaint(_RainfallPlot old) => old.history != history;

  @override
  void paint(Canvas canvas, Size size) {
    if (history.isEmpty) return;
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

    final values = history.map((e) => e.rainfallMm ?? 0).toList();
    final maxVal = math.max(values.reduce(math.max), 1.0);
    final labelStep = history.length > 8 ? (history.length / 6).ceil() : 1;
    final barWidth = math.min(20.0, (w / history.length) * 0.45);

    for (int i = 0; i < history.length; i++) {
      final x = w * (i + 0.5) / history.length;
      final barHeight = (h - 10) * (values[i] / maxVal);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - barWidth / 2, h - barHeight, barWidth, barHeight),
          const Radius.circular(3),
        ),
        pen..color = _sea,
      );
      if (i % labelStep == 0 || i == history.length - 1) {
        drawLabel(
          history[i].quarterLabel(shortYear: true),
          x,
          h + 12,
        );
      }
    }

    if (values.length >= 2) {
      final mean = values.reduce((a, b) => a + b) / values.length;
      final avgY = h - ((h - 10) * (mean / maxVal));
      pen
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
    final points = <({String label, double depth, bool isPredicted})>[
      for (final h in history)
        (
          label: h.quarterLabel(shortYear: true),
          depth: h.depthMBgl!,
          isPredicted: false,
        ),
      for (final f in forecasts)
        (
          label: '${f.targetQuarterLabel(shortYear: true)}*',
          depth: f.predictedDepthMBgl!,
          isPredicted: true,
        ),
    ];

    if (points.isEmpty) return;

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

    double xFor(int i) {
      if (points.length == 1) return (36 + w - 14) / 2;
      return 36 + (w - 50) * i / (points.length - 1);
    }

    double yFor(double depth) => 8 + (h - 10) * (depth - top) / span;

    final firstPredictedIndex = points.indexWhere((p) => p.isPredicted);
    if (firstPredictedIndex != -1) {
      final bandStart = firstPredictedIndex > 0
          ? xFor(firstPredictedIndex - 1)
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

    Offset pointOffset(int i) => Offset(xFor(i), yFor(points[i].depth));

    final labelStep = points.length > 7 ? (points.length / 5).ceil() : 1;

    for (int i = 0; i < points.length; i++) {
      if (i % labelStep == 0 || i == points.length - 1) {
        drawLabel(points[i].label, xFor(i), h + 12);
      }
      if (i == 0) continue;

      final a = pointOffset(i - 1);
      final b = pointOffset(i);
      final isPredictedSegment = points[i].isPredicted;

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
