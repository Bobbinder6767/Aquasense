import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/annual_resource_model.dart';
import '../models/district_model.dart';
import '../models/water_history_model.dart';
import '../device/forecast.dart' show localQuarter;
import 'outlook_snapshot.dart';
import 'daily_steps.dart';
import 'use_survey.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlanSession {
  final Map<String, int> choices = {};
  final Map<String, _Goal> _goals = {};
}

class _Goal {
  String use = '';
  double percent = 10;
  _Goal(int role) : plan = DayPlan(role);
  final DayPlan plan;
}

class PersonalPlan extends StatefulWidget {
  const PersonalPlan({
    super.key,
    required this.session,
    required this.user,
    required this.district,
    required this.history,
    required this.resource,
    required this.demo,
  });
  final PlanSession session;
  final String user;
  final District district;
  final List<WaterHistory> history;
  final AnnualResource? resource;
  final bool demo;
  @override
  State<PersonalPlan> createState() => _PersonalPlanState();
}

class _PersonalPlanState extends State<PersonalPlan> {
  static const roles = ['Household', 'Farm', 'Business', 'Community'];
  static const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  static const navy = Color(0xff102a43), teal = Color(0xff006c76);
  late final scope =
      '${widget.user}/${widget.district.districtId}/${widget.demo}';
  late int role = widget.session.choices[scope] ?? 0;
  late final outlook = widget.demo
      ? null
      : jsonDecode(outlookJson)[widget.district.name.trim()]
            as Map<String, dynamic>?;
  late final rain = _deviation();

  String? storage(int r) =>
      widget.demo || widget.user == 'guest' ? null : 'aqua.plan.v1/$scope/$r';
  bool loading = true;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      if (storage(0) == null) return;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      for (int r = 0; r < 4; r++) {
        final value = prefs.getString(storage(r)!);
        if (value == null || widget.session._goals.containsKey('$scope/$r'))
          continue;
        final m = jsonDecode(value) as Map;
        final goal = _Goal(r);
        goal.use = litres((m['baseline'] as num).toDouble());
        goal.percent = (m['percent'] as num).round().clamp(5, 30).toDouble();
        goal.plan.apply(m);
        widget.session._goals['$scope/$r'] = goal;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  double? _deviation() {
    if (widget.demo) return null;
    try {
      double forecast = 0, base = 0;
      for (int i = 0; i < 4; i++) {
        final q = localQuarter(widget.district.districtId, 2027, i);
        forecast += q.$1;
        base += q.$2;
      }
      return base > 0 ? 100 * (forecast / base - 1) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final goal = widget.session._goals.putIfAbsent(
      '$scope/$role',
      () => _Goal(role),
    );
    goal.plan.refresh();
    final resource = widget.resource;
    final stage = resource?.stageOfExtractionPct;
    final pressure = stage != null && stage.isFinite && stage >= 70;
    final deficit = (rain ?? 0) < 0;
    final readings = <int, double>{};
    for (final h in widget.history) {
      final t = h.quarterStart, v = h.depthMBgl;
      if (h.districtId == widget.district.districtId &&
          h.isDemo == widget.demo &&
          t != null &&
          v != null &&
          v.isFinite)
        readings[t.year * 4 + (t.month - 1) ~/ 3] = v;
    }
    final pairs = [
      for (final k in readings.keys)
        if (readings.containsKey(k - 4)) readings[k]! - readings[k - 4]!,
    ];
    final change = pairs.length >= 2
        ? pairs.reduce((a, b) => a + b) / pairs.length
        : null;
    final declining = (change ?? 0) > 0.1;
    String? peak;
    if (outlook != null && outlook!['method'] != 'historical') {
      final vals = List<num>.from(outlook!['depth_m']);
      if (vals.length == 12)
        peak = months[vals.indexOf(vals.reduce((a, b) => a > b ? a : b))];
    }
    final priority = pressure || declining;
    final facts = [
      if (stage != null && stage.isFinite)
        '${resource?.referenceYear ?? "Annual"} extraction stage • ${stage.toStringAsFixed(2)}%'
      else
        'Extraction assessment unavailable',
      if (change != null)
        'Historical depth change • ${change.toStringAsFixed(2)} m/year across ${pairs.length} matched quarters. Positive means water levels fell.'
      else
        'Too few matched quarters to infer a trend.',
      if (rain != null)
        '2027 rainfall outlook • ${rain! >= 0 ? "+" : ""}${rain!.toStringAsFixed(1)}% vs quarterly median sum.',
      if (peak != null)
        'Deepest estimated month • $peak 2027 (${outlook!["method"] == "direct" ? "12-month model" : "limited seasonal data"}).'
      else
        'No recent monthly outlook used for scheduling.',
    ];
    final tip = priority
        ? 'District pressure is elevated. Prioritize avoidable pumping and overflow.'
        : deficit
        ? 'The rainfall outlook is below baseline. Start with discretionary outdoor use.'
        : 'Focus on water running while nobody is using it.';
    final input = double.tryParse(goal.use.trim());
    final valid =
        input != null && input.isFinite && input >= 1 && input <= 1e12;
    final saved = valid ? input * goal.percent / 100 : 0.0;
    final target = valid
        ? 'At ${goal.percent.round()}%, aim to save ${saved.toStringAsFixed(1)} L/day or ${(saved * 30).toStringAsFixed(1)} L over 30 days.'
        : '';
    return Scaffold(
      backgroundColor: const Color(0xfff3f8fa),
      appBar: AppBar(title: const Text('My conservation plan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: navy,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.demo ? 'DEMO DATA' : 'DISTRICT • MAHARASHTRA',
                    style: const TextStyle(
                      color: Color(0xff71ebd3),
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    widget.district.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  for (final f in facts)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        f,
                        style: const TextStyle(
                          color: Colors.white,
                          height: 1.35,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Where do you use water?',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (int i = 0; i < 4; i++)
                  ChoiceChip(
                    label: Text(roles[i]),
                    selected: role == i,
                    onSelected: (_) {
                      FocusScope.of(context).unfocus();
                      setState(() {
                        role = i;
                        widget.session.choices[scope] = i;
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(tip),
            const SizedBox(height: 14),
            TextFormField(
              key: ValueKey(role),
              initialValue: goal.use,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Usual daily use in litres',
                border: const OutlineInputBorder(),
                errorText: goal.use.isNotEmpty && !valid
                    ? 'Enter at least 1 litre.'
                    : null,
              ),
              onChanged: (v) => setState(() {
                goal.use = v;
                goal.plan.done.clear();
              }),
            ),
            const SizedBox(height: 10),
            Text('Your reduction target • ${goal.percent.round()}%'),
            Slider(
              activeColor: teal,
              min: 5,
              max: 30,
              divisions: 5,
              value: goal.percent,
              onChanged: (v) => setState(() {
                goal.percent = v;
                goal.plan.done.clear();
              }),
            ),
            if (valid)
              Text(
                target,
                style: const TextStyle(
                  color: teal,
                  fontWeight: FontWeight.bold,
                  fontSize: 17,
                ),
              ),
            FilledButton.icon(
              icon: const Icon(Icons.tune),
              label: Text(
                goal.plan.first < 0
                    ? 'Tell us about your routine'
                    : 'Edit answers and save target',
              ),
              onPressed: !valid
                  ? null
                  : () async {
                      final result = await Navigator.of(context).push<Map>(
                        MaterialPageRoute<Map>(
                          builder: (_) => UseSurvey(
                            role: role,
                            storage: storage(role),
                            plan: goal.plan,
                            baseline: input,
                            goal: saved,
                          ),
                        ),
                      );
                      if (!mounted || result == null) return;
                      setState(() => goal.plan.apply(result['data'] as Map));
                      if (storage(role) != null && result['stored'] != true)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Device save failed. Using this session only.',
                            ),
                          ),
                        );
                    },
            ),
            if (valid && goal.plan.first >= 0) ...[
              Text(
                'Main use • ${[...sources[role], "Other / unsure"][goal.plan.first]}',
              ),
              if (goal.plan.total > input)
                const Text(
                  'Your routine exceeds daily use. Edit answers to continue.',
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: DailySteps(
                    key: ValueKey('$role/${goal.plan.day}'),
                    plan: goal.plan,
                    want: saved,
                    baseline: input,
                    update: () => setState(() {}),
                  ),
                ),
            ] else
              const Text(
                'Enter your usual water use and answer two questions to get your plan.',
              ),
            const Text(
              'Rule-based suggestions. Targets are hypothetical. Protect essential water use. Checklist progress stays in this session.',
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              icon: const Icon(Icons.copy),
              label: const Text('Copy my plan'),
              onPressed:
                  !valid || goal.plan.first < 0 || goal.plan.total > input
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text: [
                            'AquaSense • ${widget.district.name} • ${roles[role]}${widget.demo ? " • Demo" : ""}',
                            ...facts,
                            tip,
                            if (valid) ...[target, ...goal.plan.summary(saved)],
                            'Experimental estimates and hypothetical goals.',
                          ].join('\n'),
                        ),
                      );
                      if (context.mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Plan copied')),
                        );
                    },
            ),
          ],
        ),
      ),
    );
  }
}
