import 'package:flutter/material.dart';

import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../repositories/groundwater_repository.dart';

/// Shared theme tokens matching the existing Stitch dashboard design.
class AquaSenseTheme {
  AquaSenseTheme._();

  static const ink = Color(0xff102a43);
  static const sea = Color(0xff168aad);
  static const sky = Color(0xff48cae4);
  static const line = Color(0xffdce5ef);
  static const muted = Color(0xff505f76);
  static const green = Color(0xff006a60);
  static const yellow = Color(0xffca8a04);
  static const orange = Color(0xffea580c);
  static const red = Color(0xffba1a1a);
  static const grey = Color(0xff64748b);
  static const light = Color(0xffd1e4ff);
  static const background = Color(0xfff4f8fb);

  static Color extractionColor(ExtractionCategory category) {
    switch (category) {
      case ExtractionCategory.safe:
        return green;
      case ExtractionCategory.semiCritical:
        return yellow;
      case ExtractionCategory.critical:
        return orange;
      case ExtractionCategory.overExploited:
        return red;
      case ExtractionCategory.unknown:
        return grey;
    }
  }
}

/// Modal bottom sheet with search input for selecting any Maharashtra district.
class DistrictSearchSheet extends StatefulWidget {
  const DistrictSearchSheet({
    super.key,
    required this.districts,
    required this.selectedDistrict,
  });

  final List<District> districts;
  final District? selectedDistrict;

  @override
  State<DistrictSearchSheet> createState() => _DistrictSearchSheetState();
}

class _DistrictSearchSheetState extends State<DistrictSearchSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? widget.districts
        : widget.districts
            .where(
              (d) =>
                  d.name.toLowerCase().contains(trimmed) ||
                  (d.state ?? '').toLowerCase().contains(trimmed),
            )
            .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.72,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Select District',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: AquaSenseTheme.ink,
                      ),
                    ),
                  ),
                  Text(
                    '${filtered.length} of ${widget.districts.length}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AquaSenseTheme.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('district_search_field'),
                controller: _searchController,
                autofocus: false,
                decoration: InputDecoration(
                  hintText: 'Search Maharashtra district...',
                  prefixIcon: const Icon(
                    Icons.search,
                    color: AquaSenseTheme.sea,
                  ),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.clear),
                        ),
                  filled: true,
                  fillColor: AquaSenseTheme.background,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: AquaSenseTheme.line),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderSide: const BorderSide(color: AquaSenseTheme.sea),
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matching districts found.',
                          style: TextStyle(
                            fontSize: 14,
                            color: AquaSenseTheme.muted,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          color: AquaSenseTheme.line,
                        ),
                        itemBuilder: (ctx, index) {
                          final district = filtered[index];
                          final isSelected =
                              district == widget.selectedDistrict;
                          return ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            leading: Icon(
                              Icons.location_on_outlined,
                              color: isSelected
                                  ? AquaSenseTheme.sea
                                  : AquaSenseTheme.muted,
                            ),
                            title: Text(
                              district.displayLabel,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: AquaSenseTheme.ink,
                              ),
                            ),
                            trailing: isSelected
                                ? const Icon(
                                    Icons.check_circle,
                                    color: AquaSenseTheme.sea,
                                  )
                                : null,
                            onTap: () => Navigator.of(context).pop(district),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full list screen for "Regional Groundwater Assessment" ("See all").
class RegionalAssessmentScreen extends StatefulWidget {
  const RegionalAssessmentScreen({
    super.key,
    required this.assessments,
    required this.selectedDistrict,
    required this.isDemoMode,
  });

  final List<RegionalRisk> assessments;
  final District? selectedDistrict;
  final bool isDemoMode;

  @override
  State<RegionalAssessmentScreen> createState() =>
      _RegionalAssessmentScreenState();
}

class _RegionalAssessmentScreenState extends State<RegionalAssessmentScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? widget.assessments
        : widget.assessments
            .where(
              (a) =>
                  a.district.name.toLowerCase().contains(trimmed) ||
                  a.extractionCategory.label.toLowerCase().contains(trimmed),
            )
            .toList();

    return Scaffold(
      backgroundColor: AquaSenseTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'Regional Groundwater Assessment',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: AquaSenseTheme.ink,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: (widget.isDemoMode
                          ? AquaSenseTheme.sea
                          : AquaSenseTheme.green)
                      .withAlpha(26),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  widget.isDemoMode ? 'Demo Data' : 'Historical Data',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: widget.isDemoMode
                        ? AquaSenseTheme.sea
                        : AquaSenseTheme.green,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Filter by district or category...',
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AquaSenseTheme.sea,
                      ),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.clear),
                            ),
                      filled: true,
                      fillColor: Colors.white,
                      enabledBorder: OutlineInputBorder(
                        borderSide:
                            const BorderSide(color: AquaSenseTheme.line),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: const BorderSide(color: AquaSenseTheme.sea),
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onChanged: (value) => setState(() => _query = value),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Sorted by extraction stage (%) descending. Tap a district to inspect.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AquaSenseTheme.muted,
                          ),
                        ),
                      ),
                      Text(
                        '${filtered.length} districts',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AquaSenseTheme.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'No matching districts found.',
                            style: TextStyle(color: AquaSenseTheme.muted),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (ctx, index) {
                            final item = filtered[index];
                            final category = item.extractionCategory;
                            final color =
                                AquaSenseTheme.extractionColor(category);
                            final isSelected =
                                item.district == widget.selectedDistrict;
                            final stage = item.stageOfExtractionPct;
                            final year = item.annualResource?.referenceYear;
                            final depth = item.latestHistory?.depthMBgl;

                            final parts = <String>[
                              stage != null
                                  ? 'Extraction: ${stage.toStringAsFixed(2)}%'
                                  : 'Extraction: Data unavailable',
                              if (year != null) 'Ref. $year',
                              if (depth != null)
                                'Depth: ${depth.toStringAsFixed(2)} m BGL',
                            ];

                            return Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () =>
                                    Navigator.of(context).pop(item.district),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isSelected
                                          ? AquaSenseTheme.sea
                                          : AquaSenseTheme.line,
                                      width: isSelected ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 15,
                                        backgroundColor:
                                            AquaSenseTheme.background,
                                        child: Text(
                                          '${index + 1}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AquaSenseTheme.ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.district.displayLabel,
                                              style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color: AquaSenseTheme.ink,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              parts.join(' • '),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: AquaSenseTheme.muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: color.withAlpha(26),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          item.annualResource
                                                  ?.displayCategory ??
                                              category.label,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: color,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
