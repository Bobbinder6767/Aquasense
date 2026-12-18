import 'package:flutter/material.dart';

typedef Routine = (String, String, int, int, int);
const routines = <List<Routine>>[
  [
    (
      'Use less water per bath',
      'Pause the shower while soaping or mark a lower fill line on your bucket.',
      4,
      2,
      8,
    ),
    (
      'Close the tap while brushing',
      'Wet your brush, close the tap and reopen it to rinse. Keep your usual brushing time.',
      4,
      1,
      5,
    ),
    (
      'Wash dishes in batches',
      'Scrub with the tap off, then rinse the batch. Count only idle running water.',
      2,
      1,
      8,
    ),
    (
      'Sweep the courtyard',
      'Sweep loose dirt instead of hosing it away. Count only days you normally hose the area.',
      0,
      2,
      8,
    ),
    (
      'Combine laundry loads',
      'Combine compatible small loads within machine capacity. Count only cycles actually avoided today.',
      0,
      0,
      0,
    ),
    (
      'Wash with a bucket',
      'Use a measured bucket instead of a running hose. Count the difference in litres.',
      0,
      0,
      0,
    ),
    (
      'Water only dry soil',
      'Check soil before watering. Skip unnecessary watering and count only the amount avoided.',
      0,
      0,
      0,
    ),
  ],
  [
    (
      'Stop tank overflow',
      'Set a fill timer and shut off the inlet before overflow. Count only time that water normally spills.',
      1,
      3,
      20,
    ),
    (
      'Avoid watering paths',
      'Redirect overspray away from paths. Count only equivalent wasted flow, not water needed by crops.',
      1,
      2,
      10,
    ),
    (
      'Pause equipment hoses',
      'Close the nozzle between rinses while moving equipment. Keep required cleaning unchanged.',
      2,
      1,
      10,
    ),
    (
      'Sweep the yard',
      'Dry sweep loose debris before routine washdown.',
      0,
      3,
      10,
    ),
  ],
  [
    (
      'Pause wash hoses',
      'Close the nozzle between items. Keep required rinse and sanitation times unchanged.',
      4,
      1,
      8,
    ),
    (
      'Stop tank overfill',
      'Time refills and close the inlet before overflow. Count only usual spill time.',
      1,
      2,
      10,
    ),
    (
      'Sweep entrances',
      'Sweep dry outdoor debris instead of using a hose.',
      1,
      3,
      8,
    ),
    (
      'Close idle taps',
      'Close utility taps while arranging tools between cleaning tasks.',
      0,
      1,
      5,
    ),
  ],
  [
    (
      'Prevent tank overflow',
      'Assign a fill monitor to stop the inlet before water spills. Count only avoided overflow.',
      1,
      3,
      20,
    ),
    (
      'Sweep shared paths',
      'Use a broom for dry leaves on paths normally hosed down.',
      1,
      3,
      10,
    ),
    (
      'Pause common wash taps',
      'Ask users to turn taps off while scrubbing items at shared wash points.',
      2,
      1,
      5,
    ),
    (
      'Redirect sprinklers',
      'Keep spray off paved areas. Count only the equivalent wasted flow.',
      0,
      2,
      10,
    ),
  ],
];
String litres(double v) =>
    v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');

class DayPlan {
  DayPlan(int role) : items = routines[role];
  final List<Routine> items;
  int first = -1;
  late List<bool> enabled = List.filled(items.length, false);
  late List<String> direct = List.filled(items.length, '');
  late List<String> frequency = List.filled(items.length, '1');
  void apply(Map data) {
    final e = List<bool>.from(data['choices']),
        d = List<String>.from(data['litres']),
        f = List<String>.from(data['counts']);
    if (e.length != items.length ||
        d.length != items.length ||
        f.length != items.length)
      return;
    first = data['main'] as int;
    enabled = e;
    direct = d;
    frequency = f;
    done.clear();
  }

  final done = <int>{};
  String actual = '';
  String day = DateTime.now().toIso8601String().substring(0, 10);
  void refresh() {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (day != today) {
      day = today;
      done.clear();
      actual = '';
    }
  }

  double capacity(int i) => enabled[i]
      ? (double.tryParse(direct[i]) ?? 0.0) * (int.tryParse(frequency[i]) ?? 0)
      : 0.0;
  List<int> get active {
    final ids = [
      for (int i = 0; i < items.length; i++)
        if (capacity(i) > 0) i,
    ];
    ids.sort(
      (a, b) => a == b
          ? 0
          : a == first
          ? -1
          : b == first
          ? 1
          : capacity(b).compareTo(capacity(a)),
    );
    return ids;
  }

  double get total => active.fold<double>(0, (s, i) => s + capacity(i));
  double amount(int i, double want) {
    final before = active
        .takeWhile((k) => k != i)
        .fold<double>(0, (s, k) => s + capacity(k));
    return (want - before).clamp(0.0, capacity(i)).toDouble();
  }

  double planned(double want, {bool checked = false}) => active
      .where((i) => !checked || done.contains(i))
      .fold<double>(0, (s, i) => s + amount(i, want));
  String detail(int i, double want) {
    final n = int.parse(frequency[i]);
    return '${litres(amount(i, want))} L today • ${frequency[i]} × ~${litres(amount(i, want) / n)} L';
  }

  List<String> summary(double want) => [
    for (final i in active)
      if (amount(i, want) > 0)
        '${done.contains(i) ? "[x]" : "[ ]"} ${items[i].$1} • ${detail(i, want)}\n${items[i].$2}',
    'Estimated plan: ${litres(planned(want))} L/day. Based on entered assumptions.',
    if (want - planned(want) > .05)
      'Still unallocated: ${litres(want - planned(want))} L/day.',
  ];
}

class DailySteps extends StatelessWidget {
  const DailySteps({
    super.key,
    required this.plan,
    required this.want,
    required this.baseline,
    required this.update,
  });
  final DayPlan plan;
  final double want, baseline;
  final VoidCallback update;
  @override
  Widget build(BuildContext context) {
    const teal = Color(0xff006c76);
    final sum = plan.planned(want), checked = plan.planned(want, checked: true);
    final used = double.tryParse(plan.actual);
    final active = plan.active.where((i) => plan.amount(i, want) > 0).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xff102a43),
            borderRadius: BorderRadius.circular(16),
          ),
          child: DefaultTextStyle(
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.5,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily budget • ${litres(baseline - want)} L',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text('Planned savings • ${litres(sum)} of ${litres(want)} L'),
                Text(
                  want - sum > .05
                      ? 'Still needed • ${litres(want - sum)} L. Add another real activity or choose a smaller target.'
                      : 'These estimates cover your target.',
                  style: const TextStyle(color: Color(0xff7ce8d5)),
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (checked / want).clamp(0.0, 1.0).toDouble(),
                  color: const Color(0xff7ce8d5),
                ),
                Text(
                  '${active.where(plan.done.contains).length} of ${active.length} done • ~${litres(checked)} L estimated',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Text(
          'Your biggest use comes first when you can reduce it. Remaining actions are ordered by potential savings.',
        ),
        for (final i in active)
          Card(
            color: Colors.white,
            child: CheckboxListTile(
              activeColor: teal,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                plan.items[i].$1,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text('${plan.detail(i, want)}\n${plan.items[i].$2}'),
              value: plan.done.contains(i),
              onChanged: (v) {
                if (v == true) {
                  plan.done.add(i);
                } else {
                  plan.done.remove(i);
                }
                update();
              },
            ),
          ),
        const SizedBox(height: 12),
        TextFormField(
          initialValue: plan.actual,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Actual litres used today (optional)',
            border: OutlineInputBorder(),
          ),
          onChanged: (v) {
            plan.actual = v;
            update();
          },
        ),
        if (plan.actual.isNotEmpty)
          Text(
            used == null || !used.isFinite || used < 0
                ? 'Enter a valid daily total.'
                : used <= baseline - want
                ? 'Within budget • ${litres(baseline - used)} L below baseline.'
                : '${litres(used - (baseline - want))} L above your daily budget.',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        const Text(
          'Compare a full day with your usual daily use. Ticking an action only records an estimate.',
        ),
      ],
    );
  }
}
