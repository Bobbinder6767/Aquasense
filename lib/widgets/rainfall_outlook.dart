import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/district_model.dart';
import '../models/rainfall_prediction_model.dart';
import '../services/rainfall_api_service.dart';
import 'rainfall_values.dart';
import 'regional_assessment_screen.dart';

enum _ConnectionState { checking, connected, offline }

/// Dynamic Ridge Regression rainfall prediction card with grouped bar chart,
/// rule-based insights, model accuracy details, and explicit offline fallback.
class RainfallOutlook extends StatefulWidget {
  const RainfallOutlook({
    super.key,
    required this.district,
    this.allDistricts = const [],
    this.onSelectDistrict,
  });

  final District district;
  final List<District> allDistricts;
  final ValueChanged<District>? onSelectDistrict;

  @override
  State<RainfallOutlook> createState() => _RainfallOutlookState();
}

class _RainfallOutlookState extends State<RainfallOutlook> {
  static const _navy = AquaSenseTheme.ink;
  static const _ocean = AquaSenseTheme.sea;
  static const _aqua = AquaSenseTheme.sky;
  static const _muted = AquaSenseTheme.muted;
  static const _border = AquaSenseTheme.line;
  static const _green = Color(0xFF10B981);
  static const _amber = Color(0xFFF59E0B);
  static const _orange = Color(0xFFF97316);
  static const _red = Color(0xFFEF4444);

  static const List<int> _selectableYears = [
    2027,
    2025,
    2024,
    2023,
    2022,
    2021,
  ];

  static const List<String> _quarterLabels = ['Q1', 'Q2', 'Q3', 'Q4'];
  static const List<String> _quarterPeriods = [
    'Jan-Mar',
    'Apr-Jun',
    'Jul-Sep',
    'Oct-Dec',
  ];

  int _selectedYear = 2027;
  bool _isLoading = false;
  int _requestSeq = 0;
  _ConnectionState _connectionState = _ConnectionState.checking;
  String? _connectionWarning;
  String? _unavailableMessage;
  RainfallPrediction? _prediction;

  @override
  void initState() {
    super.initState();
    _checkBackendHealth();
  }

  @override
  void didUpdateWidget(covariant RainfallOutlook oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.district.districtId != widget.district.districtId) {
      // Invalidate in-flight requests and clear previous district results.
      _requestSeq++;
      setState(() {
        _isLoading = false;
        _prediction = null;
        _connectionWarning = null;
        _unavailableMessage = null;
      });
    }
  }

  Future<void> _checkBackendHealth() async {
    try {
      final health = await RainfallApiService.checkHealth();
      if (!mounted) return;
      setState(() {
        _connectionState = (health.healthy && health.modelLoaded)
            ? _ConnectionState.connected
            : _ConnectionState.offline;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _connectionState = _ConnectionState.offline;
      });
    }
  }

  Future<void> _generatePrediction() async {
    if (_isLoading) return;
    final seq = ++_requestSeq;
    final targetDistrict = widget.district;
    final targetYear = _selectedYear;

    setState(() {
      _isLoading = true;
      _connectionWarning = null;
      _unavailableMessage = null;
    });

    try {
      final result = await RainfallApiService.predict(
        districtId: targetDistrict.districtId,
        year: targetYear,
      );
      if (!mounted ||
          seq != _requestSeq ||
          widget.district.districtId != targetDistrict.districtId) {
        return;
      }
      setState(() {
        _isLoading = false;
        _connectionState = _ConnectionState.connected;
        _prediction = result;
        _connectionWarning = null;
        _unavailableMessage = null;
      });
    } on RainfallApiException catch (e) {
      if (!mounted ||
          seq != _requestSeq ||
          widget.district.districtId != targetDistrict.districtId) {
        return;
      }
      _handlePredictionFailure(targetDistrict, targetYear, e);
    } catch (_) {
      if (!mounted ||
          seq != _requestSeq ||
          widget.district.districtId != targetDistrict.districtId) {
        return;
      }
      _handlePredictionFailure(
        targetDistrict,
        targetYear,
        const RainfallApiException(
          'Unable to reach rainfall model server.',
          isNetworkOrTimeout: true,
        ),
      );
    }
  }

  void _handlePredictionFailure(
    District targetDistrict,
    int targetYear,
    RainfallApiException error,
  ) {
    final offline = error.isNetworkOrTimeout
        ? _buildOfflinePrediction(targetDistrict, targetYear)
        : null;

    setState(() {
      _isLoading = false;
      if (error.isNetworkOrTimeout) {
        _connectionState = _ConnectionState.offline;
      }
      if (offline != null) {
        _prediction = offline;
        _connectionWarning =
            'ML backend unavailable (${error.message}). Showing precomputed 2027 offline estimates.';
        _unavailableMessage = null;
      } else {
        _prediction = null;
        _connectionWarning = error.isNetworkOrTimeout ? error.message : null;
        _unavailableMessage = error.isNetworkOrTimeout
            ? 'Prediction unavailable offline for $targetYear.'
            : error.message;
      }
    });
  }

  RainfallPrediction? _buildOfflinePrediction(District district, int year) {
    if (year != 2027) return null;
    final medians = rainfallByDistrict[district.districtId];
    final ridge = ridgeByDistrict[district.districtId];
    if (medians == null ||
        ridge == null ||
        medians.length != 4 ||
        ridge.length != 4) {
      return null;
    }

    final quarters = List<RainfallQuarterPrediction>.generate(4, (i) {
      return RainfallQuarterPrediction(
        quarter: _quarterLabels[i],
        period: _quarterPeriods[i],
        predictedRainfallMm: ridge[i],
        historicalMedianMm: medians[i],
        historicalMaeMm: ridgeErrors[i],
      );
    }, growable: false);

    final annualPred =
        double.parse(ridge.fold<double>(0, (a, b) => a + b).toStringAsFixed(1));
    final annualMed = double.parse(
        medians.fold<double>(0, (a, b) => a + b).toStringAsFixed(1));
    final double? dev = annualMed > 0
        ? double.parse(
            (((annualPred - annualMed) / annualMed) * 100.0).toStringAsFixed(1),
          )
        : null;

    final status = dev == null
        ? 'baseline_unavailable'
        : dev < -10.0
            ? 'below_baseline'
            : dev > 10.0
                ? 'above_baseline'
                : 'near_baseline';

    return RainfallPrediction(
      districtId: district.districtId,
      district: district.name,
      year: 2027,
      model: 'Ridge Regression',
      modelVersion: 'rain-v1',
      unit: 'mm',
      predictionType: 'seasonal_outlook',
      inferenceMode: 'offline_precomputed',
      dataThrough: '2025-12',
      quarters: quarters,
      annualPredictedRainfallMm: annualPred,
      annualHistoricalMedianSumMm: annualMed,
      deviationPercentage: dev,
      rainfallStatus: status,
      isOfflineFallback: true,
    );
  }

  Future<void> _openDistrictPicker() async {
    if (widget.allDistricts.isEmpty || widget.onSelectDistrict == null) return;
    final picked = await showModalBottomSheet<District>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => DistrictSearchSheet(
        districts: widget.allDistricts,
        selectedDistrict: widget.district,
      ),
    );
    if (picked != null && mounted) {
      widget.onSelectDistrict!(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final activePrediction =
        _prediction?.districtId == widget.district.districtId
            ? _prediction
            : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildControlCard(),
        if (_isLoading) ...[
          const SizedBox(height: 12),
          _buildLoadingCard(),
        ],
        if (_connectionWarning != null && !_isLoading) ...[
          const SizedBox(height: 12),
          _buildNoticeBanner(
            message: _connectionWarning!,
            color: _amber,
            icon: Icons.cloud_off_outlined,
          ),
        ],
        if (_unavailableMessage != null && !_isLoading) ...[
          const SizedBox(height: 12),
          _buildUnavailableCard(_unavailableMessage!),
        ],
        if (activePrediction != null && !_isLoading) ...[
          const SizedBox(height: 12),
          _buildAnnualSummaryCard(activePrediction),
          const SizedBox(height: 12),
          _buildChartCard(activePrediction),
          const SizedBox(height: 12),
          _buildQuarterlyBreakdownCard(activePrediction),
          const SizedBox(height: 12),
          _buildInsightsCard(activePrediction),
          const SizedBox(height: 12),
          _buildAccuracyCard(activePrediction),
        ],
      ],
    );
  }

  Widget _buildControlCard() {
    final canPickDistrict =
        widget.allDistricts.isNotEmpty && widget.onSelectDistrict != null;

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Rainfall Outlook Prediction',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
              _buildStatusBadge(),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'On-demand Ridge Regression seasonal rainfall estimate based on 10-year NASA POWER history.',
            style: TextStyle(fontSize: 13, color: _muted, height: 1.35),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: canPickDistrict ? _openDistrictPicker : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on_outlined, color: _ocean, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Selected District',
                          style: TextStyle(fontSize: 11, color: _muted),
                        ),
                        Text(
                          widget.district.displayLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (canPickDistrict)
                    const Icon(Icons.search, color: _ocean, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _selectedYear,
                  decoration: InputDecoration(
                    labelText: 'Prediction Year',
                    prefixIcon:
                        const Icon(Icons.calendar_today_outlined, color: _ocean),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: _border),
                    ),
                  ),
                  items: _selectableYears.map((y) {
                    final label = y <= 2025 ? '$y (Replay)' : '$y (Outlook)';
                    return DropdownMenuItem<int>(
                      value: y,
                      child: Text(label,
                          style: const TextStyle(
                              fontSize: 14,
                              color: _navy,
                              fontWeight: FontWeight.w600)),
                    );
                  }).toList(),
                  onChanged: _isLoading
                      ? null
                      : (val) {
                          if (val != null && val != _selectedYear) {
                            setState(() {
                              _selectedYear = val;
                              _prediction = null;
                              _unavailableMessage = null;
                            });
                          }
                        },
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _border),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Model',
                        style: TextStyle(fontSize: 11, color: _muted)),
                    Text(
                      'Ridge ML v1',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isLoading ? null : _generatePrediction,
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.auto_graph_outlined),
              label: Text(
                _isLoading
                    ? 'Running Ridge Model...'
                    : 'Generate Rainfall Prediction',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _ocean,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge() {
    final activeOffline = _prediction?.isOfflineFallback == true;
    if (activeOffline) {
      return _pillBadge('Offline Estimate', _amber);
    }
    switch (_connectionState) {
      case _ConnectionState.connected:
        return _pillBadge('Model Connected', _green);
      case _ConnectionState.offline:
        return _pillBadge('Backend Offline', _amber);
      case _ConnectionState.checking:
        return _pillBadge('Checking API', _muted);
    }
  }

  Widget _buildLoadingCard() {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LinearProgressIndicator(
            minHeight: 3,
            color: _ocean,
            backgroundColor: AquaSenseTheme.light,
          ),
          const SizedBox(height: 14),
          Container(
            height: 18,
            width: 180,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF0F6),
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            height: 44,
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner({
    required String message,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12.5, color: _navy, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: _isLoading ? null : _generatePrediction,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableCard(String message) {
    return _surfaceCard(
      borderColor: _red.withAlpha(90),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.error_outline, color: _red, size: 20),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Prediction unavailable',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _isLoading ? null : _generatePrediction,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            message,
            style: const TextStyle(fontSize: 13, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _buildAnnualSummaryCard(RainfallPrediction prediction) {
    final dev = prediction.deviationPercentage;
    final devColor = dev == null
        ? _muted
        : dev < -10.0
            ? _orange
            : dev > 10.0
                ? _ocean
                : _green;
    final devLabel = dev == null
        ? 'Baseline N/A'
        : '${dev >= 0 ? '+' : ''}${dev.toStringAsFixed(1)}% vs baseline';
    final outlookLabel = prediction.predictionType == 'historical_replay'
        ? 'Historical replay (${prediction.year})'
        : 'Experimental seasonal outlook';

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${prediction.year} Annual Rainfall Estimate',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
              _pillBadge(
                prediction.isOfflineFallback ? 'Offline' : prediction.modelVersion,
                prediction.isOfflineFallback ? _amber : _ocean,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${prediction.annualPredictedRainfallMm.toStringAsFixed(1)} mm',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: _navy,
                ),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: _pillBadge(devLabel, devColor),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                '10-yr median sum: ${prediction.annualHistoricalMedianSumMm.toStringAsFixed(1)} mm',
                style: const TextStyle(fontSize: 12.5, color: _muted),
              ),
              Text(
                outlookLabel,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: _ocean,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChartCard(RainfallPrediction prediction) {
    final maxVal = prediction.quarters.fold<double>(
      10.0,
      (prev, q) => math.max(
        prev,
        math.max(q.predictedRainfallMm, q.historicalMedianMm),
      ),
    );
    final niceMaxY = _niceUpperBound(maxVal);

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quarterly Comparison (mm)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _navy,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _legendDot(_ocean, 'Ridge ML'),
              const SizedBox(width: 16),
              _legendDot(_aqua, '10-yr Median'),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: niceMaxY,
                alignment: BarChartAlignment.spaceAround,
                groupsSpace: 18,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: niceMaxY / 4,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: _border,
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: const Border(
                    bottom: BorderSide(color: _border),
                    left: BorderSide(color: _border),
                  ),
                ),
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => _navy,
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      final q = prediction.quarters[group.x.toInt()];
                      final series =
                          rodIndex == 0 ? 'Ridge ML' : '10-yr Median';
                      return BarTooltipItem(
                        '${q.quarter} (${q.period})\n$series: ${rod.toY.toStringAsFixed(1)} mm',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= prediction.quarters.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            prediction.quarters[idx].quarter,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: _navy,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 44,
                      interval: niceMaxY / 4,
                      getTitlesWidget: (value, meta) => Text(
                        value.round().toString(),
                        style: const TextStyle(fontSize: 11, color: _muted),
                      ),
                    ),
                  ),
                ),
                barGroups: List<BarChartGroupData>.generate(
                  prediction.quarters.length,
                  (i) {
                    final q = prediction.quarters[i];
                    return BarChartGroupData(
                      x: i,
                      barsSpace: 6,
                      barRods: [
                        BarChartRodData(
                          toY: q.predictedRainfallMm,
                          color: _ocean,
                          width: 14,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                        BarChartRodData(
                          toY: q.historicalMedianMm,
                          color: _aqua,
                          width: 14,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(4),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              duration: const Duration(milliseconds: 250),
            ),
          ),
        ],
      ),
    );
  }

  double _niceUpperBound(double rawMax) {
    if (rawMax <= 40) return 40;
    final step = rawMax <= 400
        ? 50.0
        : rawMax <= 1200
            ? 200.0
            : 500.0;
    return ((rawMax * 1.15) / step).ceil() * step;
  }

  Widget _buildQuarterlyBreakdownCard(RainfallPrediction prediction) {
    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quarterly Breakdown',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: _navy,
            ),
          ),
          const SizedBox(height: 6),
          _tableRow('Quarter', 'Ridge ML', '10-yr Median', header: true),
          for (final q in prediction.quarters) ...[
            const Divider(height: 1, color: _border),
            _tableRow(
              '${q.quarter} (${q.period})',
              '${q.predictedRainfallMm.toStringAsFixed(1)} mm',
              '${q.historicalMedianMm.toStringAsFixed(1)} mm',
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'NASA POWER grid near district reference coordinates. Data through ${prediction.dataThrough}.',
            style: const TextStyle(fontSize: 12, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsCard(RainfallPrediction prediction) {
    final dev = prediction.deviationPercentage;
    final String categoryLabel;
    final Color categoryColor;
    final List<String> suggestions;

    if (dev == null) {
      categoryLabel = 'Baseline unavailable';
      categoryColor = _muted;
      suggestions = const [
        'Maintain routine water demand monitoring and rainwater harvesting readiness.',
      ];
    } else if (dev < -10.0) {
      categoryLabel = 'Below historical baseline (< -10%)';
      categoryColor = _orange;
      suggestions = const [
        'Prioritize agricultural water budgeting and micro-irrigation efficiency ahead of dry quarters.',
        'Inspect and prepare groundwater recharge structures and storage reservoirs early.',
        'Monitor seasonal water demand closely across high-extraction blocks.',
      ];
    } else if (dev > 10.0) {
      categoryLabel = 'Above historical baseline (> +10%)';
      categoryColor = _ocean;
      suggestions = const [
        'Prepare rooftop rainwater harvesting and farm-pond catchment systems to capture surplus runoff.',
        'Clear check-dam and percolation-tank inlets to maximize aquifer recharge.',
        'Coordinate surface storage planning with local water resource planners.',
      ];
    } else {
      categoryLabel = 'Near historical baseline (-10% to +10%)';
      categoryColor = _green;
      suggestions = const [
        'Continue standard rainwater harvesting maintenance and seasonal groundwater recharge.',
        'Schedule irrigation using historical seasonal water budgets and soil-moisture checks.',
        'Maintain routine water demand monitoring across agricultural and domestic sectors.',
      ];
    }

    return _surfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Rainfall Insights & Suggestions',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _navy,
                  ),
                ),
              ),
              _pillBadge('Rule-based', _muted),
            ],
          ),
          const SizedBox(height: 8),
          _pillBadge(categoryLabel, categoryColor),
          const SizedBox(height: 10),
          for (final item in suggestions)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ',
                      style: TextStyle(
                          color: _ocean,
                          fontWeight: FontWeight.bold,
                          fontSize: 14)),
                  Expanded(
                    child: Text(
                      item,
                      style: const TextStyle(
                        fontSize: 13,
                        color: _navy,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'Application-defined rule-based recommendations only. Rainfall deviations alone do not establish drought, water scarcity, or flooding.',
            style: TextStyle(fontSize: 11.5, color: _muted, height: 1.35),
          ),
        ],
      ),
    );
  }

  Widget _buildAccuracyCard(RainfallPrediction prediction) {
    return _surfaceCard(
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text(
          'How accurate was it?',
          style: TextStyle(
            color: _ocean,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: [
          const Text(
            'Model: Ridge Regression (rain-v1) trained on NASA POWER MERRA-2 rainfall (1991–2025). '
            'Evaluated on 2021–2025 historical backtest across 36 Maharashtra locations:\n'
            '• Ridge Regression: MAE = 87.77 mm, RMSE = 145.68 mm\n'
            '• 10-year Seasonal Median: MAE = 92.32 mm, RMSE = 155.85 mm\n'
            'Lower MAE and RMSE indicate smaller historical prediction errors in mm (not percentage accuracy).',
            style: TextStyle(fontSize: 12.5, color: _navy, height: 1.4),
          ),
          const SizedBox(height: 8),
          _tableRow('Quarter', 'Ridge MAE', 'Median MAE', header: true),
          for (int i = 0; i < 4; i++) ...[
            const Divider(height: 1, color: _border),
            _tableRow(
              '${_quarterLabels[i]} (${_quarterPeriods[i]})',
              '${prediction.quarters[i].historicalMaeMm.toStringAsFixed(1)} mm',
              '${rainfallErrors[i].toStringAsFixed(1)} mm',
            ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Experimental seasonal estimates based on historical NASA POWER rainfall data. Actual rainfall may vary.',
            style: TextStyle(
              fontSize: 12,
              color: _muted,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _surfaceCard({required Widget child, Color borderColor = _border}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08102A43),
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _pillBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 9),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: _navy,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _tableRow(String a, String b, String c, {bool header = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Text(
              a,
              style: TextStyle(
                color: _navy,
                fontWeight: header ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              b,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: _ocean,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              c,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: _navy,
                fontWeight: header ? FontWeight.w700 : FontWeight.w500,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
