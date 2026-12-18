import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../models/forecast_model.dart';
import '../models/pdf_report_models.dart';
import '../models/rainfall_observed_model.dart';
import '../models/rainfall_prediction_model.dart';
import '../models/water_history_model.dart';
import '../repositories/groundwater_repository.dart';
import '../services/conservation_advisor.dart';
import '../services/pdf_report_service.dart';
import '../services/rainfall_api_service.dart';
import '../services/report_storage_service.dart';
import '../services/scarcity_assessment_helper.dart';

/// Full-screen PDF Report Generation & My Reports hub.
class PdfReportScreen extends StatefulWidget {
  const PdfReportScreen({
    super.key,
    required this.repository,
    required this.districts,
    required this.userScope,
    this.initialDistrict,
    this.initialHistory,
    this.initialRainfall,
    this.initialAnnualResource,
    this.initialForecasts,
    this.regionalRisks = const [],
    this.activeV1Prediction,
    this.storageService,
    this.initialTabIndex = 0,
  });

  final GroundwaterRepository repository;
  final List<District> districts;
  final String userScope;
  final District? initialDistrict;
  final List<WaterHistory>? initialHistory;
  final List<RainfallObserved>? initialRainfall;
  final AnnualResource? initialAnnualResource;
  final List<Forecast>? initialForecasts;
  final List<RegionalRisk> regionalRisks;
  final V1PredictionSnapshot? activeV1Prediction;
  final ReportStorageService? storageService;
  final int initialTabIndex;

  @override
  State<PdfReportScreen> createState() => _PdfReportScreenState();
}

class _PdfReportScreenState extends State<PdfReportScreen>
    with SingleTickerProviderStateMixin {
  static const Color _ink = Color(0xff0f172a);
  static const Color _sea = Color(0xff006782);
  static const Color _muted = Color(0xff475569);
  static const Color _line = Color(0xffd0dae2);
  static const Color _bg = Color(0xfff3f8fa);
  static const Color _amber = Color(0xffb45309);
  static const Color _red = Color(0xffb91c1c);

  late final TabController _tabController;
  late final ReportStorageService _storage;

  District? _selectedDistrict;
  bool _isLoadingData = false;
  bool _isGenerating = false;
  String? _loadError;

  List<WaterHistory> _history = const [];
  List<RainfallObserved> _rainfall = const [];
  AnnualResource? _annualResource;
  List<Forecast> _forecasts = const [];
  RainfallPrediction? _rainfallPrediction;

  bool _isLoadingReports = true;
  List<SavedPdfReport> _savedReports = const [];
  Map<String, bool> _fileExistsById = const {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
    _storage = widget.storageService ?? ReportStorageService();
    _selectedDistrict = widget.initialDistrict ??
        (widget.districts.isNotEmpty ? widget.districts.first : null);

    if (_selectedDistrict != null) {
      if (widget.initialDistrict?.districtId == _selectedDistrict!.districtId &&
          widget.initialHistory != null) {
        _history = List<WaterHistory>.from(widget.initialHistory!);
        _rainfall = List<RainfallObserved>.from(
          widget.initialRainfall ?? const <RainfallObserved>[],
        );
        _annualResource = widget.initialAnnualResource;
        _forecasts = List<Forecast>.from(
          widget.initialForecasts ?? const <Forecast>[],
        );
        _rainfallPrediction =
            ScarcityAssessmentHelper.buildOfflineRainfallPrediction(
          _selectedDistrict!,
        );
        _refreshLiveRainfallOutlook(_selectedDistrict!);
      } else {
        _loadDistrictData(_selectedDistrict!);
      }
    }
    _refreshSavedReports();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadDistrictData(District district) async {
    setState(() {
      _isLoadingData = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.repository.getWaterHistory(district.districtId),
        widget.repository.getRainfallObserved(district.districtId),
        widget.repository.getLatestAnnualResource(district.districtId),
        widget.repository.getForecastHistory(district.districtId),
      ]);
      if (!mounted) return;
      if (_selectedDistrict?.districtId != district.districtId) return;

      final history = List<WaterHistory>.from(results[0] as List<WaterHistory>);
      final rawRain =
          List<RainfallObserved>.from(results[1] as List<RainfallObserved>);
      final effectiveRain = widget.repository.isDemoMode
          ? history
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
              .toList()
          : rawRain;

      setState(() {
        _history = history;
        _rainfall = effectiveRain;
        _annualResource = results[2] as AnnualResource?;
        _forecasts = List<Forecast>.from(results[3] as List<Forecast>);
        _rainfallPrediction =
            ScarcityAssessmentHelper.buildOfflineRainfallPrediction(district);
        _isLoadingData = false;
      });
      await _refreshLiveRainfallOutlook(district);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingData = false;
        _loadError = 'Could not load district data: $error';
      });
    }
  }

  Future<void> _refreshLiveRainfallOutlook(District district) async {
    try {
      final live = await RainfallApiService.predict(
        districtId: district.districtId,
        year: 2027,
      ).timeout(const Duration(seconds: 4));
      if (!mounted || _selectedDistrict?.districtId != district.districtId) {
        return;
      }
      setState(() => _rainfallPrediction = live);
    } catch (_) {
      // Keep bundled offline 2027 NASA POWER / Ridge outlook if offline.
    }
  }

  Future<void> _refreshSavedReports() async {
    setState(() => _isLoadingReports = true);
    try {
      final reports = await _storage.loadReports(userScope: widget.userScope);
      final availability = <String, bool>{};
      for (final report in reports) {
        availability[report.id] = await _storage.hasLocalFile(report);
      }
      if (!mounted) return;
      setState(() {
        _savedReports = reports;
        _fileExistsById = availability;
        _isLoadingReports = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingReports = false);
    }
  }

  V1PredictionSnapshot? _matchingV1Prediction(District district) {
    final active = widget.activeV1Prediction;
    if (active == null) return null;
    final districtName = district.name.trim().toLowerCase();
    final activeLabel = active.districtLabel.trim().toLowerCase();
    if (activeLabel == districtName ||
        activeLabel == district.displayLabel.trim().toLowerCase() ||
        activeLabel.startsWith('$districtName,')) {
      return active;
    }
    return null;
  }

  PdfReportData _buildReportData(District district) {
    final validDepths = _history
        .where((h) => h.quarterStart != null && h.depthMBgl != null)
        .toList();
    final latestDepth = validDepths.isNotEmpty ? validDepths.last : null;
    final latestRain = _rainfall.isNotEmpty ? _rainfall.last : null;
    final trend = _computeDepthTrend(validDepths);

    final scarcity = ScarcityAssessmentHelper.compute(
      districtId: district.districtId,
      isDemoMode: widget.repository.isDemoMode,
      history: _history,
      annualResource: _annualResource,
    );

    final recs = ConservationAdvisor.buildRecommendations(
      districtName: district.name,
      annualResource: _annualResource,
      latestDepthRecord: latestDepth,
      depthTrendPerYear: trend,
      latestRainfall: latestRain,
    );

    final period = validDepths.isNotEmpty
        ? '${validDepths.first.quarterLabel()} to ${validDepths.last.quarterLabel()}'
        : (_rainfall.isNotEmpty
            ? '${_rainfall.first.quarterLabel()} to ${_rainfall.last.quarterLabel()}'
            : null);

    final modeText = widget.repository.isDemoMode
        ? 'Demonstration Mode (is_demo = true)'
        : 'Historical Data Mode (is_demo = false)';
    final dataSourceSummary =
        '$modeText | ${validDepths.length} depth records, '
        '${_rainfall.length} rainfall quarters, '
        '${_forecasts.length} stored forecasts';

    return PdfReportData(
      district: district,
      generatedAt: DateTime.now(),
      isDemoMode: widget.repository.isDemoMode,
      history: _history,
      rainfallObservations: _rainfall,
      annualResource: _annualResource,
      forecasts: _forecasts,
      v1Prediction: _matchingV1Prediction(district),
      scarcityAssessment: scarcity,
      rainfallPrediction: _rainfallPrediction ??
          ScarcityAssessmentHelper.buildOfflineRainfallPrediction(district),
      regionalRisks: widget.regionalRisks,
      recommendations: recs,
      monitoringPeriod: period,
      dataSourceSummary: dataSourceSummary,
    );
  }

  double? _computeDepthTrend(List<WaterHistory> valid) {
    if (valid.length < 2) return null;
    final first = valid.first;
    final last = valid.last;
    final days = last.quarterStart!.difference(first.quarterStart!).inDays;
    if (days <= 0) return null;
    return (last.depthMBgl! - first.depthMBgl!) / (days / 365.25);
  }

  Future<void> _generateAndOpenPreview() async {
    final district = _selectedDistrict;
    if (district == null || _isGenerating) return;

    setState(() => _isGenerating = true);
    try {
      final reportData = _buildReportData(district);
      final bytes = await PdfReportService.generateReportPdf(reportData);
      final savedEntry = await _storage.saveReportEntry(
        data: reportData,
        bytes: bytes,
        userScope: widget.userScope,
      );
      await _refreshSavedReports();
      if (!mounted) return;
      setState(() => _isGenerating = false);

      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PdfReportPreviewScreen(
            reportName: savedEntry.reportName,
            fileName: savedEntry.fileName,
            districtName: savedEntry.districtName,
            filePath: savedEntry.filePath,
            bytes: bytes,
            storageService: _storage,
          ),
        ),
      );
      if (mounted) {
        _refreshSavedReports();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isGenerating = false);
      _showSnack('Failed to generate PDF report: $error', isError: true);
    }
  }

  Future<void> _openSavedReport(SavedPdfReport report) async {
    final bytes = await _storage.readLocalBytes(report);
    if (!mounted) return;
    if (bytes == null) {
      _handleMissingReportFile(report);
      return;
    }

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PdfReportPreviewScreen(
          reportName: report.reportName,
          fileName: report.fileName,
          districtName: report.districtName,
          filePath: report.filePath,
          bytes: bytes,
          storageService: _storage,
        ),
      ),
    );
    if (mounted) {
      _refreshSavedReports();
    }
  }

  Future<void> _handleMissingReportFile(SavedPdfReport report) async {
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report File Unavailable'),
        content: Text(
          _storage.isWebPlatform
              ? 'Browser sessions do not keep raw PDF bytes after closing. Would you like to regenerate the report for ${report.districtName} or remove this entry?'
              : 'The local PDF file for "${report.reportName}" was moved or deleted from storage. Would you like to regenerate it or remove this entry?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'remove'),
            child: const Text('Remove Entry'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _sea),
            onPressed: () => Navigator.pop(ctx, 'regenerate'),
            child: const Text('Regenerate'),
          ),
        ],
      ),
    );

    if (!mounted) return;
    if (action == 'remove') {
      await _storage.deleteReport(report);
      await _refreshSavedReports();
      if (mounted) _showSnack('Removed entry from My Reports.');
    } else if (action == 'regenerate') {
      final matching = widget.districts.where(
        (d) => d.districtId == report.districtId,
      );
      if (matching.isEmpty) {
        _showSnack(
          'District ${report.districtName} is unavailable in the current list.',
          isError: true,
        );
        return;
      }
      _tabController.animateTo(0);
      setState(() => _selectedDistrict = matching.first);
      await _loadDistrictData(matching.first);
      if (mounted && _loadError == null) {
        await _generateAndOpenPreview();
      }
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? _red : null,
      ),
    );
  }

  Future<void> _openDistrictPicker() async {
    if (widget.districts.isEmpty) return;
    var query = '';
    final picked = await showModalBottomSheet<District>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = widget.districts
              .where(
                (d) =>
                    d.name.toLowerCase().contains(query) ||
                    (d.state ?? '').toLowerCase().contains(query),
              )
              .toList();
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.72,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Search Maharashtra district...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onChanged: (v) =>
                          setSheetState(() => query = v.trim().toLowerCase()),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final d = filtered[idx];
                          final selected =
                              d.districtId == _selectedDistrict?.districtId;
                          return ListTile(
                            title: Text(d.displayLabel),
                            trailing: selected
                                ? const Icon(Icons.check_circle, color: _sea)
                                : null,
                            onTap: () => Navigator.pop(ctx, d),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );

    if (picked != null && picked.districtId != _selectedDistrict?.districtId) {
      setState(() => _selectedDistrict = picked);
      await _loadDistrictData(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text('PDF Reports'),
        bottom: TabBar(
          controller: _tabController,
          labelColor: _sea,
          indicatorColor: _sea,
          tabs: const [
            Tab(icon: Icon(Icons.picture_as_pdf_outlined), text: 'Generate'),
            Tab(icon: Icon(Icons.folder_copy_outlined), text: 'My Reports'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildGenerateTab(),
          _buildMyReportsTab(),
        ],
      ),
    );
  }

  Widget _buildGenerateTab() {
    final district = _selectedDistrict;
    final scarcity = district == null
        ? null
        : ScarcityAssessmentHelper.compute(
            districtId: district.districtId,
            isDemoMode: widget.repository.isDemoMode,
            history: _history,
            annualResource: _annualResource,
          );
    final v1Match = district == null ? null : _matchingV1Prediction(district);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.repository.isDemoMode)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xfffff7ed),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xfffed7aa)),
            ),
            child: const Row(
              children: [
                Icon(Icons.science_outlined, color: _amber, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Demonstration Mode is active. Generated PDFs will clearly label all records as demo fallback data.',
                    style: TextStyle(fontSize: 12.5, color: _ink),
                  ),
                ),
              ],
            ),
          ),
        _card([
          const Text(
            '1. Select Maharashtra District',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: _ink,
            ),
          ),
          const SizedBox(height: 8),
          InkWell(
            onTap: _isGenerating ? null : _openDistrictPicker,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_on_outlined, color: _sea),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      district?.displayLabel ?? 'No districts loaded',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down, color: _muted),
                ],
              ),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        if (_isLoadingData)
          const _LoadingCard()
        else if (_loadError != null)
          _card([
            Text(_loadError!, style: const TextStyle(color: _red)),
            const SizedBox(height: 10),
            if (district != null)
              FilledButton.icon(
                onPressed: () => _loadDistrictData(district),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
          ])
        else if (district != null)
          _card([
            const Text(
              '2. Available Report Contents',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 10),
            _infoRow(
              'Data Mode',
              widget.repository.isDemoMode
                  ? 'Demonstration (Fallback)'
                  : 'Historical Dataset',
            ),
            _infoRow(
              'Groundwater Measurements',
              '${_history.where((h) => h.depthMBgl != null).length} quarters',
            ),
            _infoRow(
              'Rainfall Observations',
              '${_rainfall.where((r) => r.reportedMm != null).length} quarters',
            ),
            _infoRow(
              'Annual Resource Stage',
              _annualResource?.stageOfExtractionPct != null
                  ? '${_annualResource!.stageOfExtractionPct!.toStringAsFixed(1)}% (${_annualResource!.displayCategory})'
                  : 'Unavailable',
            ),
            _infoRow(
              'Stored AI Forecasts',
              '${_forecasts.length} records',
            ),
            _infoRow(
              'Active Session V1 Estimate',
              v1Match != null
                  ? '${v1Match.predictedLevelMBgl.toStringAsFixed(2)} m bgl'
                  : 'Not computed for ${district.name}',
            ),
            _infoRow(
              'Scarcity Risk Classification',
              scarcity?.score != null
                  ? '${scarcity!.band} (${scarcity.score}/100)'
                  : (scarcity?.band ?? 'Unavailable'),
            ),
            _infoRow(
              '2027 Rainfall Outlook',
              _rainfallPrediction != null
                  ? '${_rainfallPrediction!.annualPredictedRainfallMm.toStringAsFixed(0)} mm (${_rainfallPrediction!.isOfflineFallback ? 'Offline Ridge' : 'Live Ridge'})'
                  : 'Unavailable',
            ),
            _infoRow(
              'Regional Benchmark Districts',
              '${widget.regionalRisks.length} districts',
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _sea,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _isGenerating ? null : _generateAndOpenPreview,
                icon: _isGenerating
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.picture_as_pdf),
                label: Text(
                  _isGenerating
                      ? 'Generating PDF Report...'
                      : 'Generate & Preview PDF Report',
                ),
              ),
            ),
          ]),
      ],
    );
  }

  Widget _buildMyReportsTab() {
    if (_isLoadingReports) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_savedReports.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_open, size: 48, color: _muted),
              const SizedBox(height: 12),
              const Text(
                'No Generated Reports Yet',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Generate a district groundwater & scarcity report to preview, save, share, and reopen it here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: _muted),
              ),
              _infoRow(
              '2027 Rainfall Outlook',
              _rainfallPrediction != null
                  ? '${_rainfallPrediction!.annualPredictedRainfallMm.toStringAsFixed(0)} mm (${_rainfallPrediction!.isOfflineFallback ? 'Offline Ridge' : 'Live Ridge'})'
                  : 'Unavailable',
            ),
            _infoRow(
              'Regional Benchmark Districts',
              '${widget.regionalRisks.length} districts',
            ),
            const SizedBox(height: 14),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _sea),
                onPressed: () => _tabController.animateTo(0),
                icon: const Icon(Icons.add),
                label: const Text('Generate Report'),
              ),
            ],
          ),
        ),
      );
    }

    final fmt = DateFormat('dd MMM yyyy, HH:mm');
    return RefreshIndicator(
      onRefresh: _refreshSavedReports,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _savedReports.length,
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final report = _savedReports[index];
          final fileAvailable = _fileExistsById[report.id] == true;
          final sizeKb = (report.sizeBytes / 1024).toStringAsFixed(1);

          return _card([
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.picture_as_pdf, color: _sea, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.reportName,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${report.districtName} • ${fmt.format(report.generatedAt)} • $sizeKb KB',
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _chip(
                            report.isDemoMode ? 'Demo Data' : 'Historical',
                            report.isDemoMode ? _amber : _sea,
                          ),
                          _chip(
                            fileAvailable
                                ? 'Saved locally'
                                : (_storage.isWebPlatform
                                    ? 'Browser download only'
                                    : 'Local file missing'),
                            fileAvailable ? const Color(0xff047857) : _amber,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete entry',
                  onPressed: () async {
                    await _storage.deleteReport(report);
                    await _refreshSavedReports();
                  },
                  icon: const Icon(Icons.delete_outline, color: _muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _sea),
                  onPressed: () => _openSavedReport(report),
                  icon: const Icon(Icons.visibility_outlined, size: 17),
                  label: Text(fileAvailable ? 'Preview' : 'Reopen'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final bytes = await _storage.readLocalBytes(report);
                    if (!mounted) return;
                    if (bytes == null) {
                      _handleMissingReportFile(report);
                      return;
                    }
                    final res = await _storage.openExternally(
                      fileName: report.fileName,
                      filePath: report.filePath,
                      bytes: bytes,
                    );
                    if (mounted && !res.cancelled) {
                      _showSnack(res.message, isError: !res.success);
                    }
                  },
                  icon: const Icon(Icons.open_in_new, size: 17),
                  label: const Text('Open'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final bytes = await _storage.readLocalBytes(report);
                    if (!mounted) return;
                    if (bytes == null) {
                      _handleMissingReportFile(report);
                      return;
                    }
                    final res = await _storage.sharePdf(
                      fileName: report.fileName,
                      reportName: report.reportName,
                      districtName: report.districtName,
                      filePath: report.filePath,
                      bytes: bytes,
                    );
                    if (mounted && !res.cancelled) {
                      _showSnack(res.message, isError: !res.success);
                    }
                  },
                  icon: const Icon(Icons.share_outlined, size: 17),
                  label: const Text('Share'),
                ),
              ],
            ),
          ]);
        },
      ),
    );
  }

  Widget _card(List<Widget> children) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );

  Widget _infoRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13, color: _muted),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _chip(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withAlpha(70)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xffd0dae2)),
      ),
      child: const Column(
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Loading district data for PDF report...'),
        ],
      ),
    );
  }
}

/// In-app PDF preview screen with Open Externally, Save/Download, and Share actions.
class PdfReportPreviewScreen extends StatefulWidget {
  const PdfReportPreviewScreen({
    super.key,
    required this.reportName,
    required this.fileName,
    required this.districtName,
    required this.bytes,
    required this.storageService,
    this.filePath,
  });

  final String reportName;
  final String fileName;
  final String districtName;
  final String? filePath;
  final Uint8List bytes;
  final ReportStorageService storageService;

  @override
  State<PdfReportPreviewScreen> createState() => _PdfReportPreviewScreenState();
}

class _PdfReportPreviewScreenState extends State<PdfReportPreviewScreen> {
  static const Color _sea = Color(0xff006782);
  bool _busy = false;

  Future<void> _runAction(Future<ReportActionResult> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      if (!res.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.savedLocation != null
                  ? '${res.message} (${res.savedLocation})'
                  : res.message,
            ),
            backgroundColor: res.success ? null : const Color(0xffb91c1c),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.reportName,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Open externally',
            onPressed: _busy
                ? null
                : () => _runAction(
                      () => widget.storageService.openExternally(
                        fileName: widget.fileName,
                        filePath: widget.filePath,
                        bytes: widget.bytes,
                      ),
                    ),
            icon: const Icon(Icons.open_in_new),
          ),
          IconButton(
            tooltip: 'Save / Download',
            onPressed: _busy
                ? null
                : () => _runAction(
                      () => widget.storageService.saveToDevice(
                        fileName: widget.fileName,
                        bytes: widget.bytes,
                      ),
                    ),
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: 'Share PDF',
            onPressed: _busy
                ? null
                : () => _runAction(
                      () => widget.storageService.sharePdf(
                        fileName: widget.fileName,
                        reportName: widget.reportName,
                        districtName: widget.districtName,
                        filePath: widget.filePath,
                        bytes: widget.bytes,
                      ),
                    ),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2, color: _sea),
          Expanded(
            child: PdfPreview(
              build: (_) async => widget.bytes,
              initialPageFormat: PdfPageFormat.a4,
              pdfFileName: widget.fileName,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              useActions: false,
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xffd0dae2))),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            () => widget.storageService.openExternally(
                              fileName: widget.fileName,
                              filePath: widget.filePath,
                              bytes: widget.bytes,
                            ),
                          ),
                  icon: const Icon(Icons.open_in_new, size: 17),
                  label: const Text('Open'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _sea),
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            () => widget.storageService.saveToDevice(
                              fileName: widget.fileName,
                              bytes: widget.bytes,
                            ),
                          ),
                  icon: const Icon(Icons.download_outlined, size: 17),
                  label: const Text('Download'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _runAction(
                            () => widget.storageService.sharePdf(
                              fileName: widget.fileName,
                              reportName: widget.reportName,
                              districtName: widget.districtName,
                              filePath: widget.filePath,
                              bytes: widget.bytes,
                            ),
                          ),
                  icon: const Icon(Icons.share_outlined, size: 17),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
