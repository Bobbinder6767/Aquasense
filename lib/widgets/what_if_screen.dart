import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../repositories/groundwater_repository.dart';
import 'regional_assessment_screen.dart';

const _blue = Color(0xff006782),
    _navy = Color(0xff102a43),
    _mint = Color(0xff64e4cb);
String _pct(double v) => '${v.toStringAsFixed(2)}%';
String _signed(double v) => '${v > 0 ? "+" : ""}${v.toStringAsFixed(0)}%';

class _Plan {
  const _Plan(this.demand, this.supply, this.saving);
  final double demand, supply, saving;
  double get multiplier => (1 + demand / 100) / (1 + supply / 100);
  double before(double base) => base * multiplier;
  double after(double base) => before(base) * (1 - saving / 100);
  double get needed => ((1 - 1 / multiplier) * 100).clamp(0, 100).toDouble();
}

class WhatIfLauncher extends StatelessWidget {
  const WhatIfLauncher({
    super.key,
    required this.rows,
    required this.selectedId,
    required this.demo,
  });
  final List<RegionalRisk> rows;
  final String? selectedId;
  final bool demo;
  @override
  Widget build(BuildContext context) {
    final options =
        rows
            .where(
              (r) =>
                  r.stageOfExtractionPct?.isFinite == true &&
                  r.stageOfExtractionPct! > 0,
            )
            .toList()
          ..sort((a, b) => a.district.name.compareTo(b.district.name));
    final enabled = !demo && options.isNotEmpty;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.tune_rounded, color: _blue),
      title: const Text('What-If Simulator'),
      subtitle: Text(
        demo
            ? 'Turn off demo mode in Settings'
            : options.isEmpty
            ? 'Annual assessment unavailable'
            : 'Compare pumping and conservation plans',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: enabled
          ? () => Navigator.push<void>(
              context,
              MaterialPageRoute<void>(
                builder: (_) =>
                    _Scenario(rows: options, selectedId: selectedId),
              ),
            )
          : null,
    );
  }
}

class _Scenario extends StatefulWidget {
  const _Scenario({required this.rows, required this.selectedId});
  final List<RegionalRisk> rows;
  final String? selectedId;
  @override
  State<_Scenario> createState() => _ScenarioState();
}

class _ScenarioState extends State<_Scenario> {
  late RegionalRisk row;
  _Plan plan = const _Plan(0, 0, 0);
  _Plan? saved;
  @override
  void initState() {
    super.initState();
    row = widget.rows.firstWhere(
      (r) => r.district.districtId == widget.selectedId,
      orElse: () => widget.rows.first,
    );
  }

  static const presets = {
    'Reset': _Plan(0, 0, 0),
    'Dry year': _Plan(0, -20, 0),
    'Demand surge': _Plan(20, 0, 0),
    'Combined stress': _Plan(20, -20, 0),
    'With savings': _Plan(20, -20, 25),
  };
  Future<void> choose() async {
    final d = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DistrictSearchSheet(
        districts: widget.rows.map((r) => r.district).toList(),
        selectedDistrict: row.district,
      ),
    );
    if (!mounted || d == null || d == row.district) return;
    setState(() {
      row = widget.rows.firstWhere((r) => r.district == d);
      saved = null;
    });
  }

  Widget panel(List<Widget> children, {bool dark = false}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: dark ? _navy : Colors.white,
      border: Border.all(color: dark ? _navy : AquaSenseTheme.line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
  Widget knob(
    String title,
    double v,
    double min,
    double max,
    ValueChanged<double> onChange,
  ) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(color: _navy, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            _signed(v),
            style: const TextStyle(color: _blue, fontWeight: FontWeight.bold),
          ),
        ],
      ),
      Slider(
        min: min,
        max: max,
        value: v,
        divisions: (max - min).round(),
        label: _signed(v),
        activeColor: _blue,
        onChanged: (x) => setState(() => onChange(x.roundToDouble())),
      ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final base = row.stageOfExtractionPct!,
        pre = plan.before(base),
        post = plan.after(base);
    final delta = post - base;
    final year = row.annualResource?.referenceYear ?? '—';
    final target = (plan.needed - 1e-8).ceil();
    final scale = [
      base,
      pre,
      post,
      100.0,
      if (saved != null) saved!.after(base),
    ].reduce((a, b) => a > b ? a : b);
    Widget bar(String name, double value, Color color) => Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ),
              Text(
                _pct(value),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              minHeight: 7,
              value: value / scale,
              color: color,
              backgroundColor: Colors.white12,
            ),
          ),
        ],
      ),
    );
    final report =
        'AquaSense • ${row.district.name} • Hypothetical scenario\n$year extraction stage ${_pct(base)}\nPumping demand ${_signed(plan.demand)}, extractable resource ${_signed(plan.supply)}, savings ${plan.saving.round()}%\nBefore savings ${_pct(pre)}, after savings ${_pct(post)}.\nArithmetic scenario, not a forecast.';
    return Scaffold(
      backgroundColor: AquaSenseTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text('What-If Simulator'),
        actions: [
          IconButton(
            tooltip: 'Copy scenario',
            icon: const Icon(Icons.copy_outlined),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Scenario copied')),
                );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.location_on_outlined, color: _blue),
              title: Text(row.district.displayLabel),
              subtitle: Text('$year assessment • Hypothetical scenario'),
              trailing: const Icon(Icons.search),
              onTap: choose,
            ),
            panel([
              const Text(
                'Simulated extraction stage',
                style: TextStyle(color: Colors.white70),
              ),
              Text(
                _pct(post),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${delta.abs() < 0.005 ? "No change" : "${delta > 0 ? "+" : ""}${delta.toStringAsFixed(2)} percentage points"} vs $year',
                style: TextStyle(
                  color: delta > 0.005 ? const Color(0xffffcf8b) : _mint,
                ),
              ),
              bar('Baseline', base, const Color(0xff81b6da)),
              bar('Before savings', pre, const Color(0xffffbe66)),
              bar('After savings', post, _mint),
              if (saved != null)
                bar('Saved plan', saved!.after(base), const Color(0xffc4b5fd)),
              if (post > 100)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Pumping exceeds the assumed annual extractable resource.',
                    style: TextStyle(color: Color(0xffffcf8b)),
                  ),
                ),
            ], dark: true),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final p in presets.entries)
                  ActionChip(
                    label: Text(p.key),
                    onPressed: () => setState(() {
                      plan = p.value;
                      if (p.key == 'Reset') saved = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            panel([
              knob(
                'Pumping demand',
                plan.demand,
                -30,
                50,
                (x) => plan = _Plan(x, plan.supply, plan.saving),
              ),
              knob(
                'Extractable groundwater',
                plan.supply,
                -50,
                30,
                (x) => plan = _Plan(plan.demand, x, plan.saving),
              ),
              knob(
                'Pumping saved',
                plan.saving,
                0,
                75,
                (x) => plan = _Plan(plan.demand, plan.supply, x),
              ),
              Text(
                'After savings: ${_pct(post)}',
                style: const TextStyle(
                  color: _blue,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                target == 0
                    ? 'No savings needed to stay at or below the baseline stage.'
                    : 'Save at least $target% of adjusted pumping to stay at or below the baseline stage (rounded up).',
              ),
              if (target > 0)
                TextButton(
                  onPressed: () => setState(
                    () => plan = _Plan(
                      plan.demand,
                      plan.supply,
                      target.toDouble(),
                    ),
                  ),
                  child: Text('Apply $target% savings'),
                ),
              OutlinedButton.icon(
                onPressed: () => setState(() => saved = plan),
                icon: const Icon(Icons.bookmark_outline),
                label: Text(
                  saved == null
                      ? 'Save plan for comparison'
                      : 'Replace saved plan',
                ),
              ),
              if (saved != null)
                Text(
                  'Saved • Demand ${_signed(saved!.demand)}  /  Resource ${_signed(saved!.supply)}  /  Savings ${saved!.saving.round()}%',
                ),
            ]),
            const SizedBox(height: 10),
            const Text(
              'Scenario calculator only. It does not predict rainfall, well depth or scarcity probability.',
              style: TextStyle(color: AquaSenseTheme.muted),
            ),
            const ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('How this works'),
              children: [
                Text(
                  'Extraction stage = annual groundwater pumping divided by annual extractable groundwater × 100. The calculator scales the district baseline by the pumping change and remaining fraction after savings, then divides by the resource change factor. Example: +20% demand and −20% resource multiply the baseline by 1.2 ÷ 0.8.\n\nPresets are illustrative. A dry year assumes 20% less extractable groundwater. Rainfall and recharge are not interchangeable. Matching the historical stage is a comparison, not a guarantee of sustainable use. Saved plans last until reset, district change or leaving this screen. District changes retain the slider settings.',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
