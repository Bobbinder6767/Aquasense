import 'dart:math' as math;
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/forecast_model.dart';
import '../models/pdf_report_models.dart';
import '../models/rainfall_observed_model.dart';
import '../models/rainfall_prediction_model.dart';
import '../models/water_history_model.dart';
import '../repositories/groundwater_repository.dart';
import '../widgets/rainfall_values.dart';
import 'scarcity_assessment_helper.dart';

/// Pure PDF document builder for AquaSense groundwater & scarcity reports.
class PdfReportService {
  PdfReportService._();

  static const PdfColor _ink = PdfColor.fromInt(0xff0f172a);
  static const PdfColor _navy = PdfColor.fromInt(0xff102a43);
  static const PdfColor _sea = PdfColor.fromInt(0xff006782);
  static const PdfColor _sky = PdfColor.fromInt(0xff0ea5e9);
  static const PdfColor _teal = PdfColor.fromInt(0xff14b8a6);
  static const PdfColor _muted = PdfColor.fromInt(0xff475569);
  static const PdfColor _line = PdfColor.fromInt(0xffcbd5e1);
  static const PdfColor _bgSoft = PdfColor.fromInt(0xfff1f5f9);
  static const PdfColor _green = PdfColor.fromInt(0xff047857);
  static const PdfColor _amber = PdfColor.fromInt(0xffb45309);
  
  static const PdfColor _red = PdfColor.fromInt(0xffb91c1c);
  static const PdfColor _purple = PdfColor.fromInt(0xff6d28d9);

  
  static const List<String> _quarterPeriods = [
    'Jan-Mar',
    'Apr-Jun',
    'Jul-Sep',
    'Oct-Dec',
  ];

  static Future<Uint8List> generateReportPdf(
    PdfReportData data, {
    PdfPageFormat pageFormat = PdfPageFormat.a4,
  }) async {
    final doc = pw.Document(
      title: 'AquaSense Groundwater Report - ${data.district.name}',
      author: 'AquaSense Groundwater Monitoring',
      subject: 'Groundwater Monitoring & Water Scarcity Report',
    );

    final rainfallOutlook = data.rainfallPrediction ??
        ScarcityAssessmentHelper.buildOfflineRainfallPrediction(data.district);

    final validDepthHistory = data.history
        .where((h) => h.quarterStart != null && h.depthMBgl != null)
        .toList();
    final validRainfall = data.rainfallObservations
        .where((r) => r.quarterStart != null && r.reportedMm != null)
        .toList();

    final latestDepth =
        validDepthHistory.isNotEmpty ? validDepthHistory.last : null;
    final latestRainfall = validRainfall.isNotEmpty ? validRainfall.last : null;
    final latestForecast =
        data.forecasts.isNotEmpty ? data.forecasts.last : null;

    final generatedFmt = DateFormat('dd MMM yyyy, HH:mm');
    final modeLabel = data.isDemoMode
        ? 'DEMONSTRATION MODE (FALLBACK DATA)'
        : 'HISTORICAL DATA MODE';

    doc.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        margin: const pw.EdgeInsets.fromLTRB(30, 30, 30, 34),
        header: (context) => _buildPageHeader(
          districtName: data.district.displayLabel,
          generatedLabel: generatedFmt.format(data.generatedAt),
          isDemoMode: data.isDemoMode,
          isFirstPage: context.pageNumber == 1,
        ),
        footer: (context) => _buildPageFooter(
          pageNumber: context.pageNumber,
          pagesCount: context.pagesCount,
          isDemoMode: data.isDemoMode,
        ),
        build: (context) => [
          _buildCoverBanner(data, modeLabel, generatedFmt),
          pw.SizedBox(height: 12),
          _buildKpiGrid(
            data: data,
            latestDepth: latestDepth,
            latestRainfall: latestRainfall,
            latestForecast: latestForecast,
            rainfallOutlook: rainfallOutlook,
          ),
          pw.SizedBox(height: 14),
          _sectionTitle('1. Historical Groundwater-Level Trends'),
          pw.SizedBox(height: 6),
          _buildGroundwaterSection(data, validDepthHistory),
          pw.SizedBox(height: 14),
          _sectionTitle('2. AI Groundwater Predictions & Forecast Trajectory'),
          pw.SizedBox(height: 6),
          _buildPredictionsSection(data, validDepthHistory, latestForecast),
          pw.SizedBox(height: 14),
          _sectionTitle('3. Historical Rainfall Trends'),
          pw.SizedBox(height: 6),
          _buildHistoricalRainfallSection(data, validRainfall),
          pw.SizedBox(height: 14),
          _sectionTitle(
            '4. Seasonal Rainfall Prediction & Historical Median Comparison (NASA POWER / Ridge)',
          ),
          pw.SizedBox(height: 6),
          _buildRainfallOutlookSection(data, rainfallOutlook),
          pw.SizedBox(height: 14),
          _sectionTitle('5. Groundwater vs Rainfall Paired Analysis'),
          pw.SizedBox(height: 6),
          _buildGroundwaterVsRainfallSection(
            data,
            validDepthHistory,
            validRainfall,
          ),
          pw.SizedBox(height: 14),
          _sectionTitle('6. Water Scarcity Assessment & Risk Breakdown'),
          pw.SizedBox(height: 6),
          _buildScarcitySection(data),
          pw.SizedBox(height: 14),
          _sectionTitle('7. Regional / District-Wise Groundwater Comparison'),
          pw.SizedBox(height: 6),
          _buildRegionalComparisonSection(data),
          pw.SizedBox(height: 14),
          _sectionTitle('8. What-If Extraction Scenario Comparisons'),
          pw.SizedBox(height: 6),
          _buildWhatIfSection(data),
          pw.SizedBox(height: 14),
          _sectionTitle('9. Conservation Recommendations (Rule-Based)'),
          pw.SizedBox(height: 6),
          _buildRecommendationsSection(data),
          pw.SizedBox(height: 14),
          _sectionTitle('10. Data Sources, Experimental Limitations & Disclaimer'),
          pw.SizedBox(height: 6),
          _buildDisclaimerBox(data, rainfallOutlook),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildPageHeader({
    required String districtName,
    required String generatedLabel,
    required bool isDemoMode,
    required bool isFirstPage,
  }) {
    if (isFirstPage) return pw.SizedBox.shrink();
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 10),
      padding: const pw.EdgeInsets.only(bottom: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.7)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            _pdfSafe('AquaSense Report - $districtName'),
            style: pw.TextStyle(
              fontSize: 9,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
          pw.Text(
            _pdfSafe(
              '${isDemoMode ? 'DEMO FALLBACK' : 'HISTORICAL'} | $generatedLabel',
            ),
            style: const pw.TextStyle(fontSize: 8.5, color: _muted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildPageFooter({
    required int pageNumber,
    required int pagesCount,
    required bool isDemoMode,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 10),
      padding: const pw.EdgeInsets.only(top: 6),
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _line, width: 0.7)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              _pdfSafe(
                isDemoMode
                    ? 'AquaSense | Demonstration Mode (fallback records only) - Not for statutory decisions'
                    : 'AquaSense | Groundwater & Scarcity Monitoring - Missing metrics are marked Unavailable',
              ),
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Text(
            'Page $pageNumber of $pagesCount',
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildCoverBanner(
    PdfReportData data,
    String modeLabel,
    DateFormat generatedFmt,
  ) {
    final coords = (data.district.latitude != null &&
            data.district.longitude != null)
        ? '${data.district.latitude!.toStringAsFixed(3)} N, ${data.district.longitude!.toStringAsFixed(3)} E'
        : 'Coordinates unavailable';

    return pw.Container(
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.circular(10),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'AQUASENSE',
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xff7dd3fc),
                      letterSpacing: 1.5,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    'Comprehensive Groundwater & Water Scarcity Report',
                    style: pw.TextStyle(
                      fontSize: 15,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ],
              ),
              pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: pw.BoxDecoration(
                  color: data.isDemoMode ? _amber : _sea,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  modeLabel,
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xff1e3a5f),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _pdfSafe('District: ${data.district.displayLabel}'),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _pdfSafe('ID: ${data.district.districtId} | $coords'),
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: PdfColor.fromInt(0xffcbd5e1),
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      _pdfSafe(
                        'Generated: ${generatedFmt.format(data.generatedAt)}',
                      ),
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _pdfSafe(
                        'Coverage: ${data.monitoringPeriod ?? 'Unavailable'}',
                      ),
                      style: const pw.TextStyle(
                        fontSize: 8.5,
                        color: PdfColor.fromInt(0xffcbd5e1),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildKpiGrid({
    required PdfReportData data,
    required WaterHistory? latestDepth,
    required RainfallObserved? latestRainfall,
    required Forecast? latestForecast,
    required RainfallPrediction? rainfallOutlook,
  }) {
    final depthVal = latestDepth?.depthMBgl != null
        ? '${latestDepth!.depthMBgl!.toStringAsFixed(2)} m bgl'
        : 'Unavailable';
    final depthSub = latestDepth != null
        ? '${latestDepth.quarterLabel()} | ${latestDepth.wellCount ?? 'N/A'} wells'
        : 'No depth observation';

    final resource = data.annualResource;
    final stageVal = resource?.stageOfExtractionPct != null
        ? '${resource!.stageOfExtractionPct!.toStringAsFixed(1)}%'
        : 'Unavailable';
    final stageSub = resource != null
        ? '${resource.displayCategory} (Ref. ${resource.referenceYear ?? 'N/A'})'
        : (data.isDemoMode
            ? 'Hidden in Demo Mode'
            : 'No annual resource record');

    final rainVal = rainfallOutlook != null
        ? '${rainfallOutlook.annualPredictedRainfallMm.toStringAsFixed(0)} mm'
        : (latestRainfall?.reportedMm != null
            ? '${latestRainfall!.reportedMm!.toStringAsFixed(1)} mm'
            : 'Unavailable');
    final rainSub = rainfallOutlook != null
        ? '${rainfallOutlook.year} Outlook (${rainfallOutlook.deviationPercentage != null ? '${rainfallOutlook.deviationPercentage! >= 0 ? '+' : ''}${rainfallOutlook.deviationPercentage!.toStringAsFixed(1)}%' : 'N/A'} vs median)'
        : (latestRainfall != null
            ? latestRainfall.quarterLabel()
            : 'No rainfall data');

    final scarcity = data.scarcityAssessment;
    final riskVal = scarcity?.score != null
        ? '${scarcity!.band} (${scarcity.score}/100)'
        : (latestForecast != null
            ? latestForecast.riskCategory.label
            : (scarcity?.band ?? 'Unavailable'));
    final riskSub = scarcity?.score != null
        ? 'Deterministic Scarcity Index'
        : (latestForecast != null
            ? 'Forecast (${latestForecast.targetQuarterLabel()})'
            : 'Insufficient inputs');

    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _kpiCard('Latest Depth', depthVal, depthSub, _sea),
        ),
        pw.SizedBox(width: 7),
        pw.Expanded(
          child: _kpiCard('Extraction Stage', stageVal, stageSub, _navy),
        ),
        pw.SizedBox(width: 7),
        pw.Expanded(
          child: _kpiCard(
            rainfallOutlook != null
                ? 'Annual Rain Est.'
                : 'Latest Rainfall',
            rainVal,
            rainSub,
            _sky,
          ),
        ),
        pw.SizedBox(width: 7),
        pw.Expanded(
          child: _kpiCard(
            'Scarcity Risk',
            riskVal,
            riskSub,
            _riskColor(scarcity?.band ?? latestForecast?.riskCategory.label),
          ),
        ),
      ],
    );
  }

  static pw.Widget _kpiCard(
    String title,
    String value,
    String subtitle,
    PdfColor accent,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: _bgSoft,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _line, width: 0.7),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            _pdfSafe(title),
            style: const pw.TextStyle(fontSize: 7.5, color: _muted),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            _pdfSafe(value),
            style: pw.TextStyle(
              fontSize: 10.5,
              fontWeight: pw.FontWeight.bold,
              color: accent,
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            _pdfSafe(subtitle),
            style: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
        ],
      ),
    );
  }

  // 1. Historical Groundwater-Level Trends
  static pw.Widget _buildGroundwaterSection(
    PdfReportData data,
    List<WaterHistory> validDepthHistory,
  ) {
    if (validDepthHistory.isEmpty) {
      return _emptyNotice(
        'No groundwater depth measurements are available for ${data.district.name} in ${data.isDemoMode ? 'Demonstration Mode' : 'Historical Data Mode'}.',
      );
    }

    final depths = validDepthHistory.map((e) => e.depthMBgl!).toList();
    final minDepth = depths.reduce(math.min);
    final maxDepth = depths.reduce(math.max);
    final avgDepth = depths.reduce((a, b) => a + b) / depths.length;
    final trend = _computeDepthTrend(validDepthHistory);

    final recentRows = validDepthHistory.length > 10
        ? validDepthHistory.sublist(validDepthHistory.length - 10)
        : validDepthHistory;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(
            'Observations: ${validDepthHistory.length} quarters | '
            'Min: ${minDepth.toStringAsFixed(2)} m | '
            'Max: ${maxDepth.toStringAsFixed(2)} m | '
            'Mean: ${avgDepth.toStringAsFixed(2)} m | '
            'Annual Trend: ${trend != null ? '${trend >= 0 ? '+' : ''}${trend.toStringAsFixed(2)} m/yr (positive = deeper table)' : 'Unavailable'}',
          ),
          style: const pw.TextStyle(fontSize: 8.5, color: _ink),
        ),
        pw.SizedBox(height: 6),
        if (validDepthHistory.length >= 2) ...[
          _buildDepthChart(recentRows),
          pw.SizedBox(height: 8),
        ] else ...[
          _emptyNotice(
            'At least 2 quarterly depth observations are required to render a groundwater trend chart.',
          ),
          pw.SizedBox(height: 6),
        ],
        _buildTable(
          headers: const [
            'Quarter',
            'Depth (m bgl)',
            'Wells',
            'Consumption (MLD)',
            'Source',
          ],
          rows: [
            for (final h in recentRows)
              [
                h.quarterLabel(),
                h.depthMBgl?.toStringAsFixed(2) ?? 'Unavailable',
                h.wellCount?.toString() ?? 'N/A',
                h.consumptionMld?.toStringAsFixed(1) ?? 'N/A',
                _pdfSafe(
                  h.source?.trim().isNotEmpty == true
                      ? h.source!.trim()
                      : (h.isDemo ? 'Demo' : 'Historical'),
                ),
              ],
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildDepthChart(List<WaterHistory> rows) {
    final values = rows.map((r) => r.depthMBgl!).toList();
    final yTicks = _niceAxisTicks(values, allowZeroFloor: false);

    return _chartBox(
      title: 'Historical Groundwater Depth Trend (m bgl)',
      subtitle: 'Y-axis: Depth below ground level (m bgl) | X-axis: Quarter',
      legend: [
        _legendItem('Observed Depth (m bgl)', _sea),
      ],
      height: 155,
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(
            [for (int i = 0; i < rows.length; i++) i],
            format: (v) {
              final idx = v.round();
              if (idx < 0 || idx >= rows.length) return '';
              if (rows.length > 6 && idx % 2 != 0 && idx != rows.length - 1) {
                return '';
              }
              return rows[idx].quarterLabel(shortYear: true);
            },
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          yAxis: pw.FixedAxis(
            yTicks,
            divisions: true,
            divisionsColor: _line,
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
        ),
        datasets: [
          pw.LineDataSet(
            drawSurface: true,
            surfaceOpacity: 0.12,
            color: _sea,
            isCurved: false,
            pointSize: 3,
            data: [
              for (int i = 0; i < rows.length; i++)
                pw.PointChartValue(i.toDouble(), rows[i].depthMBgl!),
            ],
          ),
        ],
      ),
    );
  }

  // 2. AI Groundwater Predictions & Forecast Trajectory
  static pw.Widget _buildPredictionsSection(
    PdfReportData data,
    List<WaterHistory> validDepthHistory,
    Forecast? latestForecast,
  ) {
    final v1 = data.v1Prediction;
    final forecastDepths = data.forecasts
        .where((f) => f.targetQuarter != null && f.predictedDepthMBgl != null)
        .toList();

    if (v1 == null && data.forecasts.isEmpty) {
      return _emptyNotice(
        'No AI groundwater predictions are available for ${data.district.name}. '
        'Database forecasts are pending integration, and no active-session V1 estimate was computed for this district.',
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (v1 != null) ...[
          pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(
              color: _bgSoft,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _sea, width: 0.8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Active Session Estimate - AI Model Estimate (V1)',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: _sea,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  _pdfSafe(
                    'Predicted Groundwater Level: ${v1.predictedLevelMBgl.toStringAsFixed(2)} m bgl | '
                    'District: ${v1.districtLabel}'
                    '${v1.month != null ? ' | Target Month: ${v1.month}' : ''}'
                    '${v1.season != null ? ' (${v1.season})' : ''}',
                  ),
                  style: const pw.TextStyle(fontSize: 8.5, color: _ink),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
        ],
        if (forecastDepths.isNotEmpty) ...[
          if (forecastDepths.length >= 2 ||
              (validDepthHistory.isNotEmpty && forecastDepths.isNotEmpty)) ...[
            _buildForecastChart(validDepthHistory, forecastDepths),
            pw.SizedBox(height: 8),
          ],
          _buildTable(
            headers: const [
              'Target Quarter',
              'Predicted Depth',
              'Risk Level',
              'Risk Score',
              'Model Version',
            ],
            rows: [
              for (final f in data.forecasts)
                [
                  f.targetQuarterLabel(),
                  f.predictedDepthMBgl != null
                      ? '${f.predictedDepthMBgl!.toStringAsFixed(2)} m bgl'
                      : 'Unavailable',
                  f.riskCategory.label,
                  f.riskScore?.toString() ?? 'N/A',
                  _pdfSafe(f.modelVersion ?? 'N/A'),
                ],
            ],
          ),
          if ((latestForecast?.recommendation ?? '').trim().isNotEmpty) ...[
            pw.SizedBox(height: 5),
            pw.Text(
              _pdfSafe('Forecast Note: ${latestForecast!.recommendation!.trim()}'),
              style: const pw.TextStyle(fontSize: 8.5, color: _muted),
            ),
          ],
        ] else
          _emptyNotice(
            'No stored quarterly forecast records exist in the database for ${data.district.name}.',
          ),
      ],
    );
  }

  static pw.Widget _buildForecastChart(
    List<WaterHistory> history,
    List<Forecast> forecasts,
  ) {
    final histTail = history.length > 4
        ? history.sublist(history.length - 4)
        : history;
    final labels = <String>[
      for (final h in histTail) h.quarterLabel(shortYear: true),
      for (final f in forecasts) f.targetQuarterLabel(shortYear: true),
    ];
    final allDepths = <double>[
      for (final h in histTail) h.depthMBgl!,
      for (final f in forecasts) f.predictedDepthMBgl!,
    ];
    final yTicks = _niceAxisTicks(allDepths, allowZeroFloor: false);
    final splitIdx = histTail.length;

    return _chartBox(
      title: 'Groundwater Level Forecast Trajectory (m bgl)',
      subtitle:
          'Recent observed depth compared against stored ML forecast quarters',
      legend: [
        if (histTail.isNotEmpty) _legendItem('Recent Observed (m bgl)', _sea),
        _legendItem('ML Predicted Depth (m bgl)', _purple),
      ],
      height: 155,
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(
            [for (int i = 0; i < labels.length; i++) i],
            format: (v) {
              final idx = v.round();
              if (idx < 0 || idx >= labels.length) return '';
              if (labels.length > 7 && idx % 2 != 0 && idx != labels.length - 1) {
                return '';
              }
              return labels[idx];
            },
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          yAxis: pw.FixedAxis(
            yTicks,
            divisions: true,
            divisionsColor: _line,
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
        ),
        datasets: [
          if (histTail.isNotEmpty)
            pw.LineDataSet(
              color: _sea,
              pointSize: 3,
              isCurved: false,
              data: [
                for (int i = 0; i < histTail.length; i++)
                  pw.PointChartValue(i.toDouble(), histTail[i].depthMBgl!),
              ],
            ),
          pw.LineDataSet(
            color: _purple,
            pointSize: 3.5,
            isCurved: false,
            drawSurface: true,
            surfaceOpacity: 0.1,
            data: [
              if (histTail.isNotEmpty)
                pw.PointChartValue(
                  (splitIdx - 1).toDouble(),
                  histTail.last.depthMBgl!,
                ),
              for (int i = 0; i < forecasts.length; i++)
                pw.PointChartValue(
                  (splitIdx + i).toDouble(),
                  forecasts[i].predictedDepthMBgl!,
                ),
            ],
          ),
        ],
      ),
    );
  }

  // 3. Historical Rainfall Trends
  static pw.Widget _buildHistoricalRainfallSection(
    PdfReportData data,
    List<RainfallObserved> validRainfall,
  ) {
    if (validRainfall.isEmpty) {
      return _emptyNotice(
        'No quarterly observed rainfall records are available for ${data.district.name} in ${data.isDemoMode ? 'Demonstration Mode' : 'Historical Data Mode'}.',
      );
    }

    final recentRain = validRainfall.length > 8
        ? validRainfall.sublist(validRainfall.length - 8)
        : validRainfall;

    final totals = validRainfall.map((r) => r.reportedMm!).toList();
    final meanRain = totals.reduce((a, b) => a + b) / totals.length;
    final maxRain = totals.reduce(math.max);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(
            '${data.isDemoMode ? 'Source: Demo water_history fallback' : 'Source: rainfall_observed dataset'} | '
            'Quarters: ${validRainfall.length} | '
            'Mean: ${meanRain.toStringAsFixed(1)} mm/qtr | '
            'Peak: ${maxRain.toStringAsFixed(1)} mm',
          ),
          style: const pw.TextStyle(fontSize: 8.5, color: _ink),
        ),
        pw.SizedBox(height: 6),
        _buildRainfallChart(recentRain),
        pw.SizedBox(height: 8),
        _buildTable(
          headers: const ['Quarter', 'Observed Rainfall (mm)', 'Reporting Coverage'],
          rows: [
            for (final r in recentRain)
              [
                r.quarterLabel(),
                r.reportedMm?.toStringAsFixed(1) ?? 'Unavailable',
                _pdfSafe(r.coverageLabel ?? 'Coverage unavailable'),
              ],
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildRainfallChart(List<RainfallObserved> rows) {
    final values = rows.map((r) => r.reportedMm!).toList();
    final yTicks = _niceAxisTicks(values, allowZeroFloor: true);

    return _chartBox(
      title: 'Historical Quarterly Rainfall Trend (mm)',
      subtitle: 'Y-axis: Total reported rainfall (mm) | X-axis: Quarter',
      legend: [
        _legendItem('Observed Rainfall (mm)', _sky),
      ],
      height: 145,
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(
            [for (int i = 0; i < rows.length; i++) i],
            format: (v) {
              final idx = v.round();
              if (idx < 0 || idx >= rows.length) return '';
              return rows[idx].quarterLabel(shortYear: true);
            },
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          yAxis: pw.FixedAxis(
            yTicks,
            divisions: true,
            divisionsColor: _line,
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
        ),
        datasets: [
          pw.BarDataSet(
            color: _sky,
            width: rows.length <= 4 ? 20 : 12,
            data: [
              for (int i = 0; i < rows.length; i++)
                pw.PointChartValue(i.toDouble(), rows[i].reportedMm!),
            ],
          ),
        ],
      ),
    );
  }

  // 4. Seasonal Rainfall Prediction & Historical Median Comparison
  static pw.Widget _buildRainfallOutlookSection(
    PdfReportData data,
    RainfallPrediction? prediction,
  ) {
    if (prediction == null || prediction.quarters.isEmpty) {
      return _emptyNotice(
        'Experimental Ridge Regression & NASA POWER MERRA-2 seasonal rainfall estimates are unavailable for ${data.district.name}.',
      );
    }

    final dev = prediction.deviationPercentage;
    final devStr = dev != null
        ? '${dev >= 0 ? '+' : ''}${dev.toStringAsFixed(1)}%'
        : 'Unavailable';
    final statusText = _rainfallStatusLabel(prediction.rainfallStatus);
    final insights = _rainfallInsights(dev);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(9),
          decoration: pw.BoxDecoration(
            color: _bgSoft,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: _sky, width: 0.8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    _pdfSafe(
                      'Experimental Seasonal Outlook (${prediction.year}) - ${prediction.model} (${prediction.modelVersion})',
                    ),
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                  pw.Text(
                    _pdfSafe(
                      prediction.isOfflineFallback
                          ? 'OFFLINE PRECOMPUTED'
                          : 'LIVE ML API',
                    ),
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _sea,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 5),
              pw.Row(
                children: [
                  pw.Expanded(
                    child: _miniStat(
                      'Annual Predicted Total',
                      '${prediction.annualPredictedRainfallMm.toStringAsFixed(1)} mm',
                    ),
                  ),
                  pw.Expanded(
                    child: _miniStat(
                      '10-Yr Historical Median Sum',
                      '${prediction.annualHistoricalMedianSumMm.toStringAsFixed(1)} mm',
                    ),
                  ),
                  pw.Expanded(
                    child: _miniStat('Deviation vs Median', devStr),
                  ),
                  pw.Expanded(
                    child: _miniStat('Outlook Status', statusText),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                _pdfSafe(
                  'Source: NASA POWER MERRA-2 historical rainfall (1991-2025, data through ${prediction.dataThrough}) near district reference coordinates.',
                ),
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        _buildRainfallOutlookGroupedChart(prediction),
        pw.SizedBox(height: 8),
        _buildTable(
          headers: const [
            'Quarter',
            'Ridge Estimate (mm)',
            '10-Yr Median (mm)',
            'Variance (%)',
            'Ridge MAE (mm)',
            'Median MAE (mm)',
          ],
          rows: [
            for (int i = 0; i < prediction.quarters.length; i++)
              [
                '${prediction.quarters[i].quarter} (${prediction.quarters[i].period})',
                prediction.quarters[i].predictedRainfallMm.toStringAsFixed(1),
                prediction.quarters[i].historicalMedianMm.toStringAsFixed(1),
                prediction.quarters[i].historicalMedianMm > 0
                    ? '${((prediction.quarters[i].predictedRainfallMm / prediction.quarters[i].historicalMedianMm - 1) * 100).toStringAsFixed(1)}%'
                    : 'N/A',
                prediction.quarters[i].historicalMaeMm.toStringAsFixed(1),
                i < rainfallErrors.length
                    ? rainfallErrors[i].toStringAsFixed(1)
                    : 'N/A',
              ],
            [
              'Annual Total',
              prediction.annualPredictedRainfallMm.toStringAsFixed(1),
              prediction.annualHistoricalMedianSumMm.toStringAsFixed(1),
              devStr,
              '87.77 (overall)',
              '92.32 (overall)',
            ],
          ],
        ),
        pw.SizedBox(height: 6),
        pw.Container(
          padding: const pw.EdgeInsets.all(8),
          decoration: pw.BoxDecoration(
            color: _bgSoft,
            borderRadius: pw.BorderRadius.circular(5),
            border: pw.Border.all(color: _line, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Rule-Based Rainfall Insights & Model Accuracy Notes',
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _navy,
                ),
              ),
              pw.SizedBox(height: 3),
              for (final item in insights)
                pw.Text(
                  _pdfSafe('- $item'),
                  style: const pw.TextStyle(fontSize: 8, color: _ink),
                ),
              pw.SizedBox(height: 3),
              pw.Text(
                _pdfSafe(
                  '2021-2025 Backtest (36 Maharashtra locations): Ridge MAE = 87.77 mm, RMSE = 145.68 mm vs 10-yr Seasonal Median MAE = 92.32 mm, RMSE = 155.85 mm. '
                  'Experimental seasonal estimates based on historical NASA POWER MERRA-2 rainfall data; actual rainfall may vary and deviations alone do not establish drought or flooding.',
                ),
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildRainfallOutlookGroupedChart(
    RainfallPrediction prediction,
  ) {
    final qs = prediction.quarters;
    final allVals = <double>[
      for (final q in qs) q.predictedRainfallMm,
      for (final q in qs) q.historicalMedianMm,
    ];
    final yTicks = _niceAxisTicks(allVals, allowZeroFloor: true);

    return _chartBox(
      title: 'Quarterly Rainfall Prediction vs 10-Year Historical Median (mm)',
      subtitle:
          'Y-axis: Seasonal rainfall (mm) | X-axis: Quarter (Q1-Q4) | Experimental Ridge Regression vs NASA POWER 10-yr median',
      legend: [
        _legendItem('Ridge Regression Estimate (mm)', _sea),
        _legendItem('10-Year Historical Median (mm)', _sky),
      ],
      height: 155,
      child: pw.Chart(
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(
            [for (int i = 0; i < qs.length; i++) i],
            format: (v) {
              final idx = v.round();
              if (idx < 0 || idx >= qs.length) return '';
              return '${qs[idx].quarter} (${_quarterPeriods[idx]})';
            },
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          yAxis: pw.FixedAxis(
            yTicks,
            divisions: true,
            divisionsColor: _line,
            textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
        ),
        datasets: [
          pw.BarDataSet(
            color: _sea,
            width: 14,
            offset: -8,
            data: [
              for (int i = 0; i < qs.length; i++)
                pw.PointChartValue(i.toDouble(), qs[i].predictedRainfallMm),
            ],
          ),
          pw.BarDataSet(
            color: _sky,
            width: 14,
            offset: 8,
            data: [
              for (int i = 0; i < qs.length; i++)
                pw.PointChartValue(i.toDouble(), qs[i].historicalMedianMm),
            ],
          ),
        ],
      ),
    );
  }

  // 5. Groundwater vs Rainfall Paired Analysis
  static pw.Widget _buildGroundwaterVsRainfallSection(
    PdfReportData data,
    List<WaterHistory> validDepthHistory,
    List<RainfallObserved> validRainfall,
  ) {
    final rainByQuarter = <String, RainfallObserved>{};
    for (final r in validRainfall) {
      if (r.quarterStart != null && r.reportedMm != null) {
        rainByQuarter[_quarterKey(r.quarterStart!)] = r;
      }
    }

    final pairs = <_MatchedQuarterPair>[];
    for (final h in validDepthHistory) {
      if (h.quarterStart == null || h.depthMBgl == null) continue;
      final key = _quarterKey(h.quarterStart!);
      final matchedRain = rainByQuarter[key];
      if (matchedRain != null && matchedRain.reportedMm != null) {
        pairs.add(
          _MatchedQuarterPair(
            label: h.quarterLabel(shortYear: true),
            fullLabel: h.quarterLabel(),
            depthMBgl: h.depthMBgl!,
            rainfallMm: matchedRain.reportedMm!,
          ),
        );
      }
    }

    if (pairs.length < 2) {
      return _emptyNotice(
        'Insufficient quarter-matched groundwater depth and rainfall observations (${pairs.length} matched quarter(s)) to render a paired Groundwater vs Rainfall analysis.',
      );
    }

    final recentPairs =
        pairs.length > 8 ? pairs.sublist(pairs.length - 8) : pairs;
    final maxDepth = recentPairs.map((p) => p.depthMBgl).reduce(math.max);
    final minDepth = recentPairs.map((p) => p.depthMBgl).reduce(math.min);
    final maxRain = recentPairs.map((p) => p.rainfallMm).reduce(math.max);

    final corr = _pearsonCorrelation(
      recentPairs.map((p) => p.rainfallMm).toList(),
      recentPairs.map((p) => p.depthMBgl).toList(),
    );

    // Normalize both series to 0-100% of their respective observed maxima so
    // depth (m bgl) and rainfall (mm) can be visually compared on one chart.
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(
            'Matched quarters: ${pairs.length} | '
            'Depth range: ${minDepth.toStringAsFixed(2)}-${maxDepth.toStringAsFixed(2)} m bgl | '
            'Max quarterly rain: ${maxRain.toStringAsFixed(1)} mm'
            '${corr != null ? ' | Same-quarter Pearson r: ${corr.toStringAsFixed(2)}' : ''}',
          ),
          style: const pw.TextStyle(fontSize: 8.5, color: _ink),
        ),
        pw.SizedBox(height: 6),
        _chartBox(
          title: 'Groundwater Depth vs Observed Rainfall (Normalized Index %)',
          subtitle:
              'Series scaled 0-100% of period maximum to compare timing; exact units are shown in the table below',
          legend: [
            _legendItem('Rainfall (% of peak mm)', _sky),
            _legendItem('Groundwater Depth (% of max m bgl)', _navy),
          ],
          height: 150,
          child: pw.Chart(
            grid: pw.CartesianGrid(
              xAxis: pw.FixedAxis(
                [for (int i = 0; i < recentPairs.length; i++) i],
                format: (v) {
                  final idx = v.round();
                  if (idx < 0 || idx >= recentPairs.length) return '';
                  return recentPairs[idx].label;
                },
                textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
              yAxis: pw.FixedAxis(
                const [0, 25, 50, 75, 100],
                divisions: true,
                divisionsColor: _line,
                textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
            ),
            datasets: [
              pw.BarDataSet(
                color: _sky,
                width: recentPairs.length <= 4 ? 18 : 11,
                data: [
                  for (int i = 0; i < recentPairs.length; i++)
                    pw.PointChartValue(
                      i.toDouble(),
                      maxRain > 0
                          ? (recentPairs[i].rainfallMm / maxRain) * 100
                          : 0,
                    ),
                ],
              ),
              pw.LineDataSet(
                color: _navy,
                pointSize: 3,
                isCurved: false,
                data: [
                  for (int i = 0; i < recentPairs.length; i++)
                    pw.PointChartValue(
                      i.toDouble(),
                      maxDepth > 0
                          ? (recentPairs[i].depthMBgl / maxDepth) * 100
                          : 0,
                    ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        _buildTable(
          headers: const [
            'Quarter',
            'Observed Rainfall (mm)',
            'Groundwater Depth (m bgl)',
            'QoQ Depth Change',
          ],
          rows: [
            for (int i = 0; i < recentPairs.length; i++)
              [
                recentPairs[i].fullLabel,
                recentPairs[i].rainfallMm.toStringAsFixed(1),
                recentPairs[i].depthMBgl.toStringAsFixed(2),
                i == 0
                    ? '-'
                    : _signedDecimal(
                        recentPairs[i].depthMBgl - recentPairs[i - 1].depthMBgl,
                        ' m',
                      ),
              ],
          ],
        ),
      ],
    );
  }

  // 6. Water Scarcity Assessment & Risk Breakdown Visualization
  static pw.Widget _buildScarcitySection(PdfReportData data) {
    final scarcity = data.scarcityAssessment;
    if (scarcity == null) {
      return _emptyNotice('Scarcity risk classification is unavailable.');
    }

    final badgeColor = _riskColor(scarcity.band);
    final hasBreakdown = scarcity.extractionPoints != null &&
        scarcity.trendPoints != null &&
        scarcity.rainfallPoints != null;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(9),
          decoration: pw.BoxDecoration(
            color: _bgSoft,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(color: _line, width: 0.7),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: pw.BoxDecoration(
                      color: badgeColor,
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      _pdfSafe(
                        scarcity.score != null
                            ? '${scarcity.band.toUpperCase()} (${scarcity.score}/100)'
                            : scarcity.band.toUpperCase(),
                      ),
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Expanded(
                    child: pw.Text(
                      'Deterministic Screening Score (60 pts Extraction + 25 pts Depth Trend + 15 pts 2027 Rainfall Deficit)',
                      style: const pw.TextStyle(fontSize: 7.5, color: _muted),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 6),
              for (final fact in scarcity.facts)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 2),
                  child: pw.Text(
                    _pdfSafe('- $fact'),
                    style: const pw.TextStyle(fontSize: 8, color: _ink),
                  ),
                ),
            ],
          ),
        ),
        if (hasBreakdown) ...[
          pw.SizedBox(height: 8),
          _chartBox(
            title: 'Scarcity Risk Component Points (Actual vs Max Weight)',
            subtitle:
                'Y-axis: Screening points | Shows contribution of each factor to the total score',
            legend: [
              _legendItem('District Component Score (pts)', badgeColor),
              _legendItem('Maximum Factor Weight (pts)', _line),
            ],
            height: 135,
            child: pw.Chart(
              grid: pw.CartesianGrid(
                xAxis: pw.FixedAxis(
                  const [0, 1, 2],
                  format: (v) {
                    const labels = [
                      'Extraction (max 60)',
                      'Depth Trend (max 25)',
                      'Rain Deficit (max 15)',
                    ];
                    final idx = v.round();
                    return (idx >= 0 && idx < labels.length) ? labels[idx] : '';
                  },
                  textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
                ),
                yAxis: pw.FixedAxis(
                  const [0, 15, 30, 45, 60],
                  divisions: true,
                  divisionsColor: _line,
                  textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
                ),
              ),
              datasets: [
                pw.BarDataSet(
                  color: badgeColor,
                  width: 18,
                  offset: -10,
                  data: [
                    pw.PointChartValue(0, scarcity.extractionPoints!),
                    pw.PointChartValue(1, scarcity.trendPoints!),
                    pw.PointChartValue(2, scarcity.rainfallPoints!),
                  ],
                ),
                pw.BarDataSet(
                  color: _line,
                  width: 18,
                  offset: 10,
                  data: [
                    pw.PointChartValue(0, 60),
                    pw.PointChartValue(1, 25),
                    pw.PointChartValue(2, 15),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // 7. Regional / District-Wise Groundwater Comparison
  static pw.Widget _buildRegionalComparisonSection(PdfReportData data) {
    final validStageRows = data.regionalRisks
        .where((r) => r.stageOfExtractionPct?.isFinite == true)
        .toList()
      ..sort(
        (a, b) =>
            b.stageOfExtractionPct!.compareTo(a.stageOfExtractionPct!),
      );

    final validDepthRows = data.regionalRisks
        .where((r) => r.latestHistory?.depthMBgl?.isFinite == true)
        .toList()
      ..sort(
        (a, b) => b.latestHistory!.depthMBgl!
            .compareTo(a.latestHistory!.depthMBgl!),
      );

    if (validStageRows.isEmpty && validDepthRows.isEmpty) {
      return _emptyNotice(
        'Regional district-wise comparison data is unavailable in ${data.isDemoMode ? 'Demonstration Mode or unloaded session' : 'the current dataset'}.',
      );
    }

    final useStage = validStageRows.length >= 2;
    final pool = useStage ? validStageRows : validDepthRows;

    // Include up to 7 top districts, ensuring the selected district is included.
    final selectedList = <RegionalRisk>[];
    for (final row in pool.take(7)) {
      selectedList.add(row);
    }
    final hasSelected = selectedList.any(
      (r) => r.district.districtId == data.district.districtId,
    );
    if (!hasSelected) {
      final match = pool.where(
        (r) => r.district.districtId == data.district.districtId,
      );
      if (match.isNotEmpty) {
        if (selectedList.length >= 7) {
          selectedList.removeLast();
        }
        selectedList.add(match.first);
      }
    }

    final values = selectedList
        .map(
          (r) => useStage
              ? r.stageOfExtractionPct!
              : r.latestHistory!.depthMBgl!,
        )
        .toList();
    final yTicks = _niceAxisTicks(values, allowZeroFloor: true);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(
            useStage
                ? 'Comparing ${selectedList.length} Maharashtra districts by 2025 Stage of Extraction (%) - 70% Semi-Critical, 100% Over-Exploited.'
                : 'Comparing ${selectedList.length} Maharashtra districts by latest observed groundwater depth (m bgl).',
          ),
          style: const pw.TextStyle(fontSize: 8.5, color: _ink),
        ),
        pw.SizedBox(height: 6),
        if (selectedList.length >= 2) ...[
          _chartBox(
            title: useStage
                ? 'Regional Extraction Stage Comparison (%)'
                : 'Regional Latest Groundwater Depth Comparison (m bgl)',
            subtitle:
                'Highest-ranked Maharashtra districts alongside ${data.district.name}',
            legend: [
              _legendItem(
                useStage ? 'Extraction Stage (%)' : 'Latest Depth (m bgl)',
                _sea,
              ),
            ],
            height: 145,
            child: pw.Chart(
              grid: pw.CartesianGrid(
                xAxis: pw.FixedAxis(
                  [for (int i = 0; i < selectedList.length; i++) i],
                  format: (v) {
                    final idx = v.round();
                    if (idx < 0 || idx >= selectedList.length) return '';
                    final name = selectedList[idx].district.name;
                    return name.length > 9 ? '${name.substring(0, 8)}.' : name;
                  },
                  textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
                ),
                yAxis: pw.FixedAxis(
                  yTicks,
                  divisions: true,
                  divisionsColor: _line,
                  textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
                ),
              ),
              datasets: [
                pw.BarDataSet(
                  color: _sea,
                  width: 16,
                  data: [
                    for (int i = 0; i < selectedList.length; i++)
                      pw.PointChartValue(
                        i.toDouble(),
                        useStage
                            ? selectedList[i].stageOfExtractionPct!
                            : selectedList[i].latestHistory!.depthMBgl!,
                      ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
        ],
        _buildTable(
          headers: const [
            'District',
            'Extraction Stage',
            'Category',
            'Latest Depth',
            'Latest Rainfall',
          ],
          rows: [
            for (final r in selectedList)
              [
                _pdfSafe(
                  r.district.districtId == data.district.districtId
                      ? '${r.district.name} (Selected)'
                      : r.district.name,
                ),
                r.stageOfExtractionPct != null
                    ? '${r.stageOfExtractionPct!.toStringAsFixed(1)}%'
                    : 'Unavailable',
                r.extractionCategory.label,
                r.latestHistory?.depthMBgl != null
                    ? '${r.latestHistory!.depthMBgl!.toStringAsFixed(2)} m'
                    : 'Unavailable',
                r.latestRainfall?.reportedMm != null
                    ? '${r.latestRainfall!.reportedMm!.toStringAsFixed(1)} mm'
                    : 'Unavailable',
              ],
          ],
        ),
      ],
    );
  }

  // 8. What-If Scenario Comparisons (exact arithmetic formulas from WhatIfLauncher)
  static pw.Widget _buildWhatIfSection(PdfReportData data) {
    final baseStage = data.annualResource?.stageOfExtractionPct;
    if (data.isDemoMode || baseStage == null || !baseStage.isFinite || baseStage <= 0) {
      return _emptyNotice(
        'What-If extraction scenario comparison is unavailable because it requires a valid non-demo annual extraction stage assessment.',
      );
    }

    const scenarios = <_WhatIfPreset>[
      _WhatIfPreset('Baseline', 0, 0, 0),
      _WhatIfPreset('Dry year', 0, -20, 0),
      _WhatIfPreset('Demand surge', 20, 0, 0),
      _WhatIfPreset('Combined stress', 20, -20, 0),
      _WhatIfPreset('With 25% savings', 20, -20, 25),
    ];

    final postValues = scenarios.map((s) => s.after(baseStage)).toList();
    final yTicks = _niceAxisTicks([...postValues, 100.0], allowZeroFloor: true);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(
            'Arithmetic scenario benchmarks computed from ${data.annualResource?.referenceYear ?? 'latest'} baseline extraction stage (${baseStage.toStringAsFixed(2)}%) using the What-If Simulator formula (not a physical forecast).',
          ),
          style: const pw.TextStyle(fontSize: 8.5, color: _ink),
        ),
        pw.SizedBox(height: 6),
        _chartBox(
          title: 'What-If Simulated Extraction Stage Comparison (%)',
          subtitle:
              'Y-axis: Resulting extraction stage (%) | 70% = Semi-Critical, 100% = Over-Exploited threshold',
          legend: [
            _legendItem('Simulated Extraction Stage (%)', _teal),
          ],
          height: 140,
          child: pw.Chart(
            grid: pw.CartesianGrid(
              xAxis: pw.FixedAxis(
                [for (int i = 0; i < scenarios.length; i++) i],
                format: (v) {
                  final idx = v.round();
                  return (idx >= 0 && idx < scenarios.length)
                      ? scenarios[idx].name
                      : '';
                },
                textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
              yAxis: pw.FixedAxis(
                yTicks,
                divisions: true,
                divisionsColor: _line,
                textStyle: const pw.TextStyle(fontSize: 7, color: _muted),
              ),
            ),
            datasets: [
              pw.BarDataSet(
                color: _teal,
                width: 18,
                data: [
                  for (int i = 0; i < scenarios.length; i++)
                    pw.PointChartValue(i.toDouble(), postValues[i]),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 8),
        _buildTable(
          headers: const [
            'Scenario',
            'Demand / Supply / Savings',
            'Before Savings (%)',
            'After Savings (%)',
            'Delta vs Baseline',
          ],
          rows: [
            for (final s in scenarios)
              [
                s.name,
                '${_signedInt(s.demand)}% / ${_signedInt(s.supply)}% / ${s.saving.round()}%',
                '${s.before(baseStage).toStringAsFixed(2)}%',
                '${s.after(baseStage).toStringAsFixed(2)}%',
                _signedDecimal(s.after(baseStage) - baseStage, '%'),
              ],
          ],
        ),
      ],
    );
  }

  // 9. Conservation Recommendations
  static pw.Widget _buildRecommendationsSection(PdfReportData data) {
    if (data.recommendations.isEmpty) {
      return _emptyNotice('No rule-based conservation recommendations generated.');
    }
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < data.recommendations.length; i++)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  '${i + 1}. ',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _green,
                  ),
                ),
                pw.Expanded(
                  child: pw.Text(
                    _pdfSafe(data.recommendations[i]),
                    style: const pw.TextStyle(fontSize: 8.5, color: _ink),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // 10. Data Sources, Experimental Limitations & Disclaimer
  static pw.Widget _buildDisclaimerBox(
    PdfReportData data,
    RainfallPrediction? rainfallOutlook,
  ) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        color: _bgSoft,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _line, width: 0.7),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            _pdfSafe('Active Data Summary: ${data.dataSourceSummary}'),
            style: pw.TextStyle(
              fontSize: 8.5,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            _pdfSafe(
              data.isDemoMode
                  ? 'IMPORTANT: This report was generated in Demonstration Mode (is_demo = true fallback records). '
                      'Demo figures are strictly separated from real historical records and must not be used for policy or statutory compliance.'
                  : 'Data Provenance: Groundwater levels, rainfall observations, annual resource assessments, and forecasts reflect AquaSense database records available at generation time. '
                      '${rainfallOutlook != null ? 'Seasonal rainfall outlook uses Ridge Regression (rain-v1) trained on NASA POWER MERRA-2 rainfall (1991-2025) and is explicitly experimental; actual rainfall may vary. ' : ''}'
                      'Scarcity screening points and What-If scenarios are deterministic arithmetic screening models, not probabilistic forecasts. Missing fields are explicitly marked Unavailable and never fabricated.',
            ),
            style: const pw.TextStyle(fontSize: 7.8, color: _muted),
          ),
        ],
      ),
    );
  }

  static pw.Widget _chartBox({
    required String title,
    required String subtitle,
    required List<pw.Widget> legend,
    required double height,
    required pw.Widget child,
  }) {
    return pw.Container(
      height: height,
      padding: const pw.EdgeInsets.fromLTRB(9, 8, 12, 8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line, width: 0.7),
        borderRadius: pw.BorderRadius.circular(6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Text(
                  _pdfSafe(title),
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _navy,
                  ),
                ),
              ),
              pw.Wrap(spacing: 8, children: legend),
            ],
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            _pdfSafe(subtitle),
            style: const pw.TextStyle(fontSize: 7, color: _muted),
          ),
          pw.SizedBox(height: 4),
          pw.Expanded(child: child),
        ],
      ),
    );
  }

  static pw.Widget _legendItem(String label, PdfColor color) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Container(width: 7, height: 7, color: color),
        pw.SizedBox(width: 3),
        pw.Text(
          _pdfSafe(label),
          style: const pw.TextStyle(fontSize: 7, color: _muted),
        ),
      ],
    );
  }

  static pw.Widget _miniStat(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          _pdfSafe(label),
          style: const pw.TextStyle(fontSize: 7, color: _muted),
        ),
        pw.SizedBox(height: 1),
        pw.Text(
          _pdfSafe(value),
          style: pw.TextStyle(
            fontSize: 8.5,
            fontWeight: pw.FontWeight.bold,
            color: _ink,
          ),
        ),
      ],
    );
  }

  static pw.Widget _sectionTitle(String title) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 3),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _sea, width: 1.1)),
      ),
      child: pw.Text(
        _pdfSafe(title),
        style: pw.TextStyle(
          fontSize: 11,
          fontWeight: pw.FontWeight.bold,
          color: _navy,
        ),
      ),
    );
  }

  static pw.Widget _emptyNotice(String message) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: _bgSoft,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _line, width: 0.7),
      ),
      child: pw.Text(
        _pdfSafe(message),
        style: const pw.TextStyle(fontSize: 8.2, color: _muted),
      ),
    );
  }

  static pw.Widget _buildTable({
    required List<String> headers,
    required List<List<String>> rows,
  }) {
    return pw.TableHelper.fromTextArray(
      headers: headers.map(_pdfSafe).toList(),
      data: rows.map((r) => r.map(_pdfSafe).toList()).toList(),
      headerStyle: pw.TextStyle(
        fontSize: 7.8,
        fontWeight: pw.FontWeight.bold,
        color: PdfColors.white,
      ),
      headerDecoration: const pw.BoxDecoration(color: _navy),
      cellStyle: const pw.TextStyle(fontSize: 7.8, color: _ink),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
      rowDecoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: _line, width: 0.4)),
      ),
      oddRowDecoration: const pw.BoxDecoration(color: _bgSoft),
    );
  }

  static List<double> _niceAxisTicks(
    List<double> values, {
    required bool allowZeroFloor,
  }) {
    final rawMin = values.reduce(math.min);
    final rawMax = values.reduce(math.max);
    final span = math.max(1.0, rawMax - rawMin);
    final yMin = allowZeroFloor
        ? 0.0
        : math.max(0.0, (rawMin - span * 0.15).floorToDouble());
    final yMax = (rawMax + math.max(1.0, span * 0.15)).ceilToDouble();
    final step = math.max(1.0, ((yMax - yMin) / 4).ceilToDouble());
    final ticks = <double>[];
    for (double v = yMin; v <= yMax + 0.001; v += step) {
      ticks.add(double.parse(v.toStringAsFixed(1)));
    }
    if (ticks.length < 2) {
      ticks.add(yMin + 1);
    }
    return ticks;
  }

  static double? _computeDepthTrend(List<WaterHistory> valid) {
    if (valid.length < 2) return null;
    final first = valid.first;
    final last = valid.last;
    final days = last.quarterStart!.difference(first.quarterStart!).inDays;
    if (days <= 0) return null;
    return (last.depthMBgl! - first.depthMBgl!) / (days / 365.25);
  }

  static double? _pearsonCorrelation(List<double> xs, List<double> ys) {
    if (xs.length != ys.length || xs.length < 3) return null;
    final meanX = xs.reduce((a, b) => a + b) / xs.length;
    final meanY = ys.reduce((a, b) => a + b) / ys.length;
    double num = 0;
    double denX = 0;
    double denY = 0;
    for (int i = 0; i < xs.length; i++) {
      final dx = xs[i] - meanX;
      final dy = ys[i] - meanY;
      num += dx * dy;
      denX += dx * dx;
      denY += dy * dy;
    }
    final den = math.sqrt(denX * denY);
    if (den <= 0 || !den.isFinite) return null;
    return num / den;
  }

  static String _quarterKey(DateTime dt) =>
      '${dt.year}-Q${((dt.month - 1) ~/ 3) + 1}';

  static String _signedDecimal(double v, String suffix) =>
      '${v > 0 ? '+' : ''}${v.toStringAsFixed(2)}$suffix';

  static String _signedInt(double v) =>
      '${v > 0 ? '+' : ''}${v.toStringAsFixed(0)}';

  static String _rainfallStatusLabel(String status) {
    switch (status) {
      case 'below_baseline':
        return 'Below Baseline (< -10%)';
      case 'above_baseline':
        return 'Above Baseline (> +10%)';
      case 'near_baseline':
        return 'Near Baseline (-10% to +10%)';
      default:
        return 'Baseline Unavailable';
    }
  }

  static List<String> _rainfallInsights(double? dev) {
    if (dev == null) {
      return const [
        'Maintain routine water demand monitoring and rainwater harvesting readiness.',
      ];
    }
    if (dev < -10.0) {
      return const [
        'Below historical baseline (< -10%): prioritize agricultural water budgeting and micro-irrigation ahead of dry quarters.',
        'Inspect and prepare groundwater recharge structures and storage reservoirs early.',
        'Monitor seasonal water demand closely across high-extraction blocks.',
      ];
    }
    if (dev > 10.0) {
      return const [
        'Above historical baseline (> +10%): prepare rooftop rainwater harvesting and farm-pond catchment systems to capture surplus runoff.',
        'Clear check-dam and percolation-tank inlets to maximize aquifer recharge.',
        'Coordinate surface storage planning with local water resource planners.',
      ];
    }
    return const [
      'Near historical baseline (-10% to +10%): continue standard rainwater harvesting maintenance and seasonal groundwater recharge.',
      'Schedule irrigation using historical seasonal water budgets and soil-moisture checks.',
      'Maintain routine water demand monitoring across agricultural and domestic sectors.',
    ];
  }

  static PdfColor _riskColor(String? label) {
    switch ((label ?? '').trim().toLowerCase()) {
      case 'low':
        return _green;
      case 'moderate':
        return _amber;
      case 'high':
      case 'severe':
      case 'critical':
        return _red;
      default:
        return _muted;
    }
  }

  static String _pdfSafe(String input) {
    return input
        .replaceAll('•', '-')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('→', '->')
        .replaceAll('’', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"');
  }
}

class _MatchedQuarterPair {
  const _MatchedQuarterPair({
    required this.label,
    required this.fullLabel,
    required this.depthMBgl,
    required this.rainfallMm,
  });

  final String label;
  final String fullLabel;
  final double depthMBgl;
  final double rainfallMm;
}

class _WhatIfPreset {
  const _WhatIfPreset(this.name, this.demand, this.supply, this.saving);

  final String name;
  final double demand;
  final double supply;
  final double saving;

  double get multiplier => (1 + demand / 100) / (1 + supply / 100);
  double before(double base) => base * multiplier;
  double after(double base) => before(base) * (1 - saving / 100);
}
