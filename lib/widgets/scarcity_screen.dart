import 'package:flutter/material.dart';
import '../models/water_history_model.dart';
import '../repositories/groundwater_repository.dart';
import '../services/supabase_service.dart';
import 'rainfall_values.dart';

class ScarcityLauncher extends StatelessWidget {
  final List<RegionalRisk> rows;
  final bool demo;
  const ScarcityLauncher({super.key, required this.rows, required this.demo});
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.water_drop_outlined, color: Color(0xff006782)),
    title: const Text('Water scarcity risk'),
    subtitle: Text(
      demo
          ? 'Turn off demo mode in Settings'
          : rows.isEmpty
          ? 'No district assessments'
          : 'Compare districts and explore risk factors',
    ),
    trailing: const Icon(Icons.chevron_right),
    onTap: demo || rows.isEmpty
        ? null
        : () => Navigator.of(
            context,
          ).push<void>(MaterialPageRoute<void>(builder: (_) => _Screen(rows))),
  );
}

// Experimental screening weights. Scores are points, never probabilities.
int scarcityPoints(double extraction, double change, double deviation) =>
    (60 * (extraction / 100).clamp(0, 1) +
            25 * (change / 2).clamp(0, 1) +
            15 * (-deviation / 20).clamp(0, 1))
        .round();

class _Result {
  final String name;
  final int? score;
  final List<String> facts;
  _Result(this.name, this.score, this.facts);
  String get band => score == null
      ? 'Unranked'
      : score! <= 25
      ? 'Low'
      : score! <= 50
      ? 'Moderate'
      : score! <= 75
      ? 'High'
      : 'Severe';
  Color get color => score == null
      ? Colors.blueGrey
      : score! <= 25
      ? Colors.teal.shade800
      : score! <= 50
      ? Colors.brown.shade700
      : score! <= 75
      ? Colors.deepOrange.shade800
      : Colors.red.shade900;
}

_Result _assess(RegionalRisk row, List<WaterHistory> history) {
  final id = row.district.districtId;
  final readings = <int, double>{};
  var sparse = false;
  for (final h in history) {
    final date = h.quarterStart, depth = h.depthMBgl;
    if (date == null ||
        depth == null ||
        !depth.isFinite ||
        h.isDemo ||
        h.districtId != id)
      continue;
    readings[date.year * 4 + (date.month - 1) ~/ 3] = depth;
    if ((h.wellCount ?? 0) < 2) sparse = true;
  }
  final dates = readings.keys.toList()..sort();
  final changes = [
    for (final k in dates)
      if (readings.containsKey(k - 4)) readings[k]! - readings[k - 4]!,
  ];
  final change = changes.length < 2
      ? null
      : changes.reduce((a, b) => a + b) / changes.length;
  double? total(List<double>? values) =>
      values == null ||
          values.length != 4 ||
          values.any((v) => !v.isFinite || v < 0)
      ? null
      : values.reduce((a, b) => a + b);
  final rain = total(ridgeByDistrict[id]),
      normal = total(rainfallByDistrict[id]);
  final deviation = rain == null || normal == null || normal <= 0
      ? null
      : 100 * (rain / normal - 1);
  final stage = row.stageOfExtractionPct;
  final valid =
      stage != null &&
      stage.isFinite &&
      stage >= 0 &&
      row.annualResource?.referenceYear == 2025;
  final score = valid && change != null && deviation != null
      ? scarcityPoints(stage, change, deviation)
      : null;
  String quarter(int k) => 'Q${k % 4 + 1} ${k ~/ 4}';
  return _Result(row.district.name, score, [
    valid
        ? '2025 extraction stage • ${stage.toStringAsFixed(2)}%'
        : 'Missing valid 2025 extraction stage',
    if (dates.isNotEmpty)
      'Depth observations • ${quarter(dates.first)} to ${quarter(dates.last)}',
    change == null
        ? 'Need two same-quarter annual pairs. Found ${changes.length}.'
        : 'Mean depth change • ${change.toStringAsFixed(2)} m/year across ${changes.length} pairs. Positive means water fell.',
    if (sparse)
      'Limited coverage • Some quarters have one well or an unknown count.',
    deviation == null
        ? 'Incomplete rainfall outlook'
        : '2027 rainfall • ${deviation.toStringAsFixed(1)}% vs sum of quarterly medians',
    'Suggested actions',
    if (score == null)
      'Collect missing observations before comparing this district.',
    if (valid && stage >= 70)
      'Audit high-volume pumping and review irrigation schedules.',
    if (change != null && change > 0)
      'Check declining levels against repeat measurements at the same wells.',
    if (deviation != null && deviation < 0)
      'Plan dry-season reserves and inspect rainwater storage.',
    if (score != null && stage! < 70 && change! <= 0 && deviation! >= 0)
      'Continue quarterly monitoring and check for distribution losses.',
  ]);
}

class _Screen extends StatefulWidget {
  final List<RegionalRisk> rows;
  const _Screen(this.rows);
  @override
  State<_Screen> createState() => _ScreenState();
}

class _ScreenState extends State<_Screen> {
  late Future<List<_Result>> data = _load();
  String query = '';
  Future<List<_Result>> _load() async {
    final raw = await SupabaseService.client
        .from('water_history')
        .select('district_id,quarter_start,depth_m_bgl,well_count,is_demo')
        .eq('is_demo', false)
        .order('quarter_start', ascending: false)
        .limit(1000)
        .timeout(const Duration(seconds: 20));
    if (raw.length >= 1000) throw StateError('History requires pagination');
    final history = raw.map((e) => WaterHistory.fromJson(e)).toList();
    return widget.rows.map((r) => _assess(r, history)).toList()..sort((a, b) {
      final order = (b.score ?? -1).compareTo(a.score ?? -1);
      return order == 0 ? a.name.compareTo(b.name) : order;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xfff3f8fa),
    appBar: AppBar(title: const Text('Water scarcity risk')),
    body: SafeArea(
      child: FutureBuilder<List<_Result>>(
        future: data,
        builder: (context, snapshot) {
          if (snapshot.hasError)
            return Center(
              child: TextButton(
                onPressed: () => setState(() => data = _load()),
                child: const Text('Could not load history • Retry'),
              ),
            );
          if (!snapshot.hasData)
            return const Center(child: CircularProgressIndicator());
          final rows = snapshot.data!;
          final ranked = rows.where((r) => r.score != null).length;
          final visible = rows
              .where((r) => r.name.toLowerCase().contains(query))
              .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: const Color(0xff102a43),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MAHARASHTRA   /   EXPERIMENTAL INDEX',
                      style: TextStyle(color: Color(0xff78eada), fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$ranked of ${rows.length} districts scored',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 21,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Higher scores suggest greater pressure. Historical groundwater data and a 2027 rainfall outlook cannot establish current shortages.',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),
              const ExpansionTile(
                title: Text('How scores work'),
                children: [
                  Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Illustrative weights, unvalidated. This score is neither a probability nor an official classification.\n\n60 points for 2025 extraction, scaling from 0 to 100%.\n25 for mean annual depth increase, scaling from 0 to 2 m using same-quarter pairs.\n15 for a rainfall deficit from 0 to 20% using bundled 2027 Ridge estimates against 10-year quarterly medians.\n\nEach factor is capped. Missing inputs or fewer than two pairs leave a district unranked. Well coverage may vary.\n\nLow 0–25 • Moderate 26–50 • High 51–75 • Severe 76–100.',
                    ),
                  ),
                ],
              ),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search districts',
                ),
                onChanged: (v) =>
                    setState(() => query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 10),
              if (visible.isEmpty) const Text('No matching district'),
              for (final r in visible)
                Card(
                  child: ExpansionTile(
                    key: PageStorageKey<String>(r.name),
                    title: Text(r.name),
                    subtitle: Text(
                      r.score == null
                          ? 'Unranked • Data gaps'
                          : '${r.band} • ${r.score}/100',
                      style: TextStyle(
                        color: r.color,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      for (final line in r.facts)
                        Padding(
                          padding: const EdgeInsets.only(top: 9),
                          child: Text(
                            line,
                            style: TextStyle(
                              fontWeight: line == 'Suggested actions'
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
