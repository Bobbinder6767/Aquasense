import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'daily_steps.dart';

const sources = [
  [
    'Bathing',
    'Bathroom taps',
    'Dishes',
    'Outdoor cleaning',
    'Laundry',
    'Vehicle washing',
    'Garden',
  ],
  ['Tank filling', 'Irrigation', 'Equipment washing', 'Yard cleaning'],
  ['Equipment washing', 'Tank filling', 'Outdoor cleaning', 'Utility taps'],
  ['Shared tanks', 'Public paths', 'Common wash points', 'Landscaping'],
];

class UseSurvey extends StatefulWidget {
  final int role;
  final String? storage;
  final DayPlan plan;
  final double baseline, goal;
  const UseSurvey({
    super.key,
    required this.role,
    required this.storage,
    required this.plan,
    required this.baseline,
    required this.goal,
  });
  @override
  State<UseSurvey> createState() => _UseSurveyState();
}

class _UseSurveyState extends State<UseSurvey> {
  late final labels = sources[widget.role];
  late int main = widget.plan.first;
  late final choices = List<bool>.from(widget.plan.enabled);
  late final custom = List<String>.from(widget.plan.direct);
  late final counts = List<String>.from(widget.plan.frequency);

  bool saving = false;
  @override
  Widget build(BuildContext context) {
    final pick = [
      for (int i = 0; i < labels.length; i++)
        if (choices[i]) i,
    ];
    double? capacity(int i) {
      final count = int.tryParse(counts[i]);
      final value = double.tryParse(custom[i]);
      if (count == null ||
          count < 1 ||
          count > 100000 ||
          value == null ||
          !value.isFinite ||
          value <= 0 ||
          value > widget.baseline)
        return null;
      return value * count;
    }

    final sum = pick.fold<double>(0, (n, i) => n + (capacity(i) ?? 0));
    final ok =
        main >= 0 &&
        pick.isNotEmpty &&
        pick.every((i) => capacity(i) != null) &&
        sum <= widget.baseline;
    return Scaffold(
      appBar: AppBar(title: const Text('Your water routine')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Text(
              'Goal • save ${litres(widget.goal)} L/day',
              style: const TextStyle(
                color: Color(0xff006c76),
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '1. Where do you use the most water?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (int i = 0; i <= labels.length; i++)
                  ChoiceChip(
                    label: Text(
                      i == labels.length ? 'Other / unsure' : labels[i],
                    ),
                    selected: main == i,
                    onSelected: (_) => setState(() => main = i),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              '2. What can you realistically change today?',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Choose only habits you can change. Enter avoidable litres per use, not total water used. Skip anything you already do.',
            ),
            for (int i = 0; i < labels.length; i++)
              Card(
                key: ValueKey(i),
                child: Column(
                  children: [
                    CheckboxListTile(
                      activeColor: const Color(0xff006c76),
                      title: Text(labels[i]),
                      subtitle: Text(widget.plan.items[i].$2),
                      value: choices[i],
                      onChanged: (v) => setState(() => choices[i] = v == true),
                    ),
                    if (choices[i])
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          children: [
                            if (i < 4)
                              const Text(
                                'Example: 2 avoidable minutes × 8 L/min = 16 L. Measure your own flow and enter the result.',
                              ),
                            if (widget.role == 0 && i == 0)
                              const Text(
                                'Bucket example: 20 L normally, 15 L planned → enter 5 L saved per bath.',
                              ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: TextFormField(
                                    initialValue: counts[i],
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Times today',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) =>
                                        setState(() => counts[i] = v),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextFormField(
                                    initialValue: custom[i],
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    decoration: const InputDecoration(
                                      labelText: 'L saved/use',
                                      border: OutlineInputBorder(),
                                    ),
                                    onChanged: (v) =>
                                        setState(() => custom[i] = v),
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              capacity(i) == null
                                  ? 'Enter a whole count and positive litres.'
                                  : 'Up to ${litres(capacity(i)!)} L today',
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            Text(
              sum > widget.baseline
                  ? 'Savings exceed your daily use. Check your entries.'
                  : sum < widget.goal
                  ? 'Estimated potential • ${litres(sum)} L. Shortfall • ${litres(widget.goal - sum)} L.'
                  : 'Estimated potential • ${litres(sum)} L. Your goal fits these assumptions.',
            ),
            const Text(
              'Protect drinking, hygiene and essential use. Avoid counting the same litres twice.',
            ),
            Text(
              widget.storage == null
                  ? 'Guest or demo • session only'
                  : 'Saved for this account, district and role on this device.',
            ),
            FilledButton(
              onPressed: !ok || saving
                  ? null
                  : () async {
                      setState(() => saving = true);
                      final data = {
                        'main': main,
                        'choices': choices,
                        'litres': custom,
                        'counts': counts,
                        'baseline': widget.baseline,
                        'percent': widget.goal / widget.baseline * 100,
                      };
                      bool stored = false;
                      if (widget.storage != null) {
                        try {
                          stored = await (await SharedPreferences.getInstance())
                              .setString(widget.storage!, jsonEncode(data));
                        } catch (_) {}
                      }
                      if (!context.mounted) return;
                      Navigator.pop(context, {'data': data, 'stored': stored});
                    },
              child: const Text('Build my daily plan'),
            ),
          ],
        ),
      ),
    );
  }
}
