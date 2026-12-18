import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../repositories/groundwater_repository.dart';
import 'regional_assessment_screen.dart';

const _navy = AquaSenseTheme.ink;

LatLng? _point(RegionalRisk r) {
  final a = r.district.latitude, b = r.district.longitude;
  if (a == null ||
      b == null ||
      !a.isFinite ||
      !b.isFinite ||
      a.abs() > 85 ||
      b.abs() > 180)
    return null;
  return LatLng(a, b);
}

// Merge the nearest screen-space groups until their marker hit boxes are clear.
// Only 36 districts; projected positions change with zoom, not map translation.
class _Group {
  _Group(this.center, this.members);
  Offset center;
  final List<RegionalRisk> members;
}

List<_Group> _cluster(MapCamera camera, List<RegionalRisk> rows) {
  final groups = [
    for (final r in rows) _Group(camera.projectAtZoom(_point(r)!), [r]),
  ];
  while (groups.length > 1) {
    int a = -1, b = -1;
    double nearest = 2304.0;
    for (int i = 0; i < groups.length; i++) {
      for (int j = i + 1; j < groups.length; j++) {
        final distance = (groups[i].center - groups[j].center).distanceSquared;
        if (distance < nearest) {
          nearest = distance;
          a = i;
          b = j;
        }
      }
    }
    if (a < 0) break;
    final x = groups[a], y = groups.removeAt(b);
    x.center =
        (x.center * x.members.length.toDouble() +
            y.center * y.members.length.toDouble()) /
        (x.members.length + y.members.length).toDouble();
    x.members.addAll(y.members);
  }
  return groups;
}

class AquaDistrictMap extends StatefulWidget {
  const AquaDistrictMap({
    super.key,
    required this.rows,
    required this.onAnalytics,
    required this.mode,
  });
  final List<RegionalRisk> rows;
  final ValueChanged<District> onAnalytics;
  final String mode;
  @override
  State<AquaDistrictMap> createState() => _AquaDistrictMapState();
}

class _AquaDistrictMapState extends State<AquaDistrictMap>
    with SingleTickerProviderStateMixin {
  final _map = MapController();
  late final AnimationController _flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  );
  bool ready = false, failed = false;
  int retry = 0;
  RegionalRisk? chosen;
  ExtractionCategory? filter;
  List<RegionalRisk> get valid =>
      widget.rows.where((r) => _point(r) != null).toList();
  CameraFit fit(List<RegionalRisk> rows) => CameraFit.coordinates(
    coordinates: rows.map((r) => _point(r)!).toList(),
    padding: const EdgeInsets.fromLTRB(30, 30, 68, 42),
    maxZoom: 11,
  );
  @override
  void dispose() {
    _flight.dispose();
    _map.dispose();
    super.dispose();
  }

  void zoom(int delta) {
    if (!ready) return;
    _flight.stop();
    final c = _map.camera;
    _map.move(c.center, (c.zoom + delta).clamp(3, 18).toDouble());
  }

  void overview([ExtractionCategory? category]) {
    _flight.stop();
    setState(() {
      chosen = null;
      filter = category;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ready) return;
      final points = valid
          .where((r) => filter == null || r.extractionCategory == filter)
          .toList();
      if (points.isNotEmpty) _map.fitCamera(fit(points));
    });
  }

  void focusDistrict(RegionalRisk row) {
    final p = _point(row);
    _flight.stop();
    final hidden = filter != null && filter != row.extractionCategory;
    setState(() {
      chosen = row;
      if (hidden) filter = null;
    });
    if (hidden)
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Showing all categories for this district.'),
          duration: Duration(seconds: 1),
        ),
      );
    if (!ready || p == null) return;
    final start = _map.camera.center;
    final z = _map.camera.zoom;
    void tick() {
      if (!mounted || !ready) return;
      final t = Curves.easeInOut.transform(_flight.value);
      _map.move(
        LatLng(
          start.latitude + (p.latitude - start.latitude) * t,
          start.longitude + (p.longitude - start.longitude) * t,
        ),
        z + (10.5 - z) * t,
      );
    }

    _flight.addListener(tick);
    _flight
        .forward(from: 0)
        .whenCompleteOrCancel(() => _flight.removeListener(tick));
  }

  Future<void> pick(List<RegionalRisk> rows) async {
    _flight.stop();
    final list = rows.map((r) => r.district).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    final d = await showModalBottomSheet<District>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (_) => DistrictSearchSheet(
        districts: list,
        selectedDistrict: chosen?.district,
      ),
    );
    if (!mounted || d == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    for (final r in widget.rows) {
      if (r.district == d) {
        focusDistrict(r);
        break;
      }
    }
  }

  void openGroup(_Group g) {
    if (!ready) return;
    _flight.stop();
    if (g.members.length == 1) {
      focusDistrict(g.members.first);
      return;
    }
    final z = _map.camera.zoom;
    if (z >= 17.9) {
      pick(g.members);
      return;
    }
    final fitCamera = fit(g.members).fit(_map.camera);
    _map.move(
      fitCamera.center,
      fitCamera.zoom <= z + 0.1
          ? (z + 2).clamp(3, 18).toDouble()
          : fitCamera.zoom,
    );
  }

  Widget markers(BuildContext context) {
    final camera = MapCamera.of(context);
    final visible = valid
        .where((r) => filter == null || filter == r.extractionCategory)
        .toList();
    final selected = chosen;
    final groups = _cluster(
      camera,
      visible.where((r) => r != selected).toList(),
    );
    if (selected != null && visible.contains(selected))
      groups.add(_Group(camera.projectAtZoom(_point(selected)!), [selected]));
    return MarkerLayer(
      markers: [
        for (final group in groups)
          Marker(
            point: camera.unprojectAtZoom(group.center),
            width: 44,
            height: 44,
            child: Semantics(
              button: true,
              label: group.members.length == 1
                  ? group.members.first.district.name
                  : '${group.members.length} districts',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => openGroup(group),
                child: Center(child: pin(group)),
              ),
            ),
          ),
      ],
    );
  }

  Widget pin(_Group group) {
    final row = group.members.first;
    final many = group.members.length > 1;
    final active = !many && chosen == row;
    final size = many
        ? 38.0
        : active
        ? 31.0
        : 23.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: many
            ? _navy
            : AquaSenseTheme.extractionColor(row.extractionCategory),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          if (active)
            const BoxShadow(color: Color(0x9948cae4), spreadRadius: 6),
          const BoxShadow(
            color: Colors.black26,
            blurRadius: 5,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: many
          ? Text(
              '${group.members.length}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            )
          : active
          ? const Icon(Icons.location_on, color: Colors.white, size: 18)
          : null,
    );
  }

  Widget control(String title, IconData icon, VoidCallback action) =>
      IconButton(
        tooltip: title,
        icon: Icon(icon, color: _navy),
        onPressed: action,
      );
  Widget panel(RegionalRisk r) {
    final h = r.latestHistory,
        rain = r.latestRainfall,
        annual = r.annualResource;
    final wells = h?.wellCount;
    final score = r.stageOfExtractionPct;
    final category = r.extractionCategory;
    return Material(
      color: Colors.white,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 2, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.district.displayLabel,
                    style: const TextStyle(
                      color: _navy,
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                control('Close details', Icons.close, () {
                  _flight.stop();
                  setState(() => chosen = null);
                }),
              ],
            ),
            if (_point(r) == null) const Text('Coordinates unavailable'),
            Text(
              'Extraction • ${annual?.referenceYear ?? "—"}   ${score == null ? "—" : "${score.toStringAsFixed(2)}%"}   ${category.label}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AquaSenseTheme.extractionColor(category),
              ),
            ),
            Text(
              h?.depthMBgl == null
                  ? 'Groundwater depth unavailable'
                  : '${h!.quarterLabel()} • ${h.depthMBgl!.toStringAsFixed(2)} m BGL • ${wells ?? "—"} wells',
            ),
            if (wells != null && wells < 5)
              const Text(
                'Limited coverage • fewer than 5 wells',
                style: TextStyle(color: Color(0xff995000)),
              ),
            Text(
              rain?.reportedMm == null
                  ? 'Rainfall unavailable'
                  : '${rain!.quarterLabel()} • ${rain.reportedMm!.toStringAsFixed(1)} mm reported • ${rain.reportingDays ?? "—"}/${rain.quarterDays ?? "—"} days',
            ),
            TextButton(
              onPressed: () => widget.onAnalytics(r.district),
              child: const Text('View District Analytics →'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rows.isEmpty)
      return const Center(
        child: Text('No districts available. Refresh to retry.'),
      );
    final points = valid;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Groundwater Extraction Map\n${widget.mode} • Approximate locations',
                  style: const TextStyle(
                    color: _navy,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              control('Reset map', Icons.center_focus_strong, () => overview()),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.search),
              title: Text(
                chosen?.district.name ??
                    'Search ${widget.rows.length} districts',
              ),
              trailing: const Icon(Icons.expand_more),
              onTap: () => pick(widget.rows),
            ),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            children: [
              for (final c in <ExtractionCategory?>[
                null,
                ...ExtractionCategory.values,
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    selected: filter == c,
                    avatar: c == null
                        ? null
                        : CircleAvatar(
                            backgroundColor: AquaSenseTheme.extractionColor(c),
                          ),
                    label: Text(
                      '${c?.label ?? "All"} ${widget.rows.where((r) => c == null || c == r.extractionCategory).length}',
                    ),
                    onSelected: (_) => overview(c),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final show = chosen != null;
              final panelHeight = show
                  ? (box.maxHeight * 0.43).clamp(0.0, 220.0).toDouble()
                  : 0.0;
              return Column(
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (points.isNotEmpty)
                          FlutterMap(
                            mapController: _map,
                            options: MapOptions(
                              initialCameraFit: fit(points),
                              minZoom: 3,
                              maxZoom: 18,
                              onMapReady: () {
                                ready = true;
                              },
                              onPositionChanged: (_, gesture) {
                                if (gesture) _flight.stop();
                              },
                              interactionOptions: const InteractionOptions(
                                flags:
                                    InteractiveFlag.all &
                                    ~InteractiveFlag.rotate,
                              ),
                            ),
                            children: [
                              TileLayer(
                                key: ValueKey(retry),
                                urlTemplate:
                                    'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                userAgentPackageName:
                                    'AquaSense-Maharashtra/1.0',
                                errorTileCallback: (tile, error, trace) {
                                  if (!failed)
                                    WidgetsBinding.instance
                                        .addPostFrameCallback((_) {
                                          if (mounted && !failed)
                                            setState(() => failed = true);
                                        });
                                },
                              ),
                              Builder(builder: markers),
                            ],
                          )
                        else
                          const Center(
                            child: Text('No coordinates. Use district search.'),
                          ),
                        if (points.isNotEmpty)
                          Positioned(
                            right: 8,
                            top: 8,
                            bottom: 28,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Material(
                                elevation: 3,
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                child: SingleChildScrollView(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      control(
                                        'Zoom in',
                                        Icons.add,
                                        () => zoom(1),
                                      ),
                                      control(
                                        'Zoom out',
                                        Icons.remove,
                                        () => zoom(-1),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (failed)
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Material(
                              color: Colors.white,
                              child: Row(
                                children: [
                                  TextButton(
                                    onPressed: () => pick(widget.rows),
                                    child: const Text('Tiles missing • List'),
                                  ),
                                  control(
                                    'Retry tiles',
                                    Icons.refresh,
                                    () => setState(() {
                                      failed = false;
                                      retry++;
                                    }),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        Positioned(
                          left: 0,
                          bottom: 0,
                          child: Material(
                            color: Colors.white,
                            child: InkWell(
                              onTap: () => launchUrl(
                                Uri.parse(
                                  'https://www.openstreetmap.org/copyright',
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(5),
                                child: Text(
                                  '© OpenStreetMap contributors',
                                  style: TextStyle(fontSize: 11, color: _navy),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (show)
                    SizedBox(height: panelHeight, child: panel(chosen!)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
