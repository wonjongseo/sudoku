import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../core/enums/difficulty.dart';
import '../features/specialist_learning.dart';
import '../features/puzzle_features.dart';

String _duration(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class SpecialistLearningView extends StatelessWidget {
  const SpecialistLearningView({
    super.key,
    required this.records,
    required this.now,
  });
  final List<Map<String, dynamic>> records;
  final DateTime now;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final actions = aggregateProcess(records, 'counts');
    final techniques = aggregateProcess(records, 'hints').entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final today = dailyUtcDate(now);
    final daily = [
      for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i)),
    ];
    final amounts = [
      for (final date in daily)
        records.where((r) {
          final d = r['date'];
          return r['won'] == true &&
              d is String &&
              DateTime.tryParse(d) != null &&
              utcDay(DateTime.parse(d)) == utcDay(date);
        }).length,
    ];
    final max = amounts.fold<int>(1, (a, b) => a > b ? a : b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'surface_learning_report'.tr,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('${'surface_7_days'.tr} · ${'wins'.tr}'),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < daily.length; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Semantics(
                        label: '${utcDay(daily[i])}: ${amounts[i]}',
                        child: Column(
                          children: [
                            Text(
                              '${amounts[i]}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            Container(
                              height: 4 + 52 * amounts[i] / max,
                              decoration: BoxDecoration(
                                color: colors.primary,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                            Text(
                              '${daily[i].day}',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(),
            for (final d in Difficulty.values)
              Builder(
                builder: (_) {
                  final played = records
                      .where((r) => r['difficulty'] == d.name)
                      .toList();
                  final wins = played
                      .where((r) => r['won'] == true && r['seconds'] is int)
                      .toList();
                  final total = wins.fold<int>(
                    0,
                    (s, r) => s + (r['seconds'] as int),
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${d.translationKey.tr} · ${wins.length}/${played.length} · ${'average'.tr}: ${wins.isEmpty ? '—' : _duration(total ~/ wins.length)}',
                        ),
                        LinearProgressIndicator(
                          value: played.isEmpty
                              ? 0
                              : wins.length / played.length,
                        ),
                      ],
                    ),
                  );
                },
              ),
            const Divider(),
            Text(
              'surface_process_summary'.tr,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('surface_process_limit'.tr),
            if (actions.isEmpty)
              const Text('—')
            else
              Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  for (final item in [
                    ('entry', 'surface_entries'),
                    ('wrong', 'mistakes'),
                    ('note', 'notes'),
                    ('undo', 'undo'),
                    ('redo', 'redo'),
                    ('hint', 'hint'),
                  ])
                    Chip(
                      label: Text('${item.$2.tr}: ${actions[item.$1] ?? 0}'),
                    ),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              'surface_technique_usage'.tr,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('surface_technique_usage_help'.tr),
            if (techniques.isEmpty)
              const Text('—')
            else
              for (final item in techniques.take(9))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(_name(item.key).tr),
                  trailing: Text('${item.value}'),
                ),
          ],
        ),
      ),
    );
  }

  String _name(String name) => switch (name) {
    'nakedSingle' => 'surface_tech_naked_single',
    'hiddenSingle' => 'surface_tech_hidden_single',
    'lockedCandidates' => 'surface_tech_locked',
    'nakedPair' => 'surface_tech_naked_pair',
    'hiddenPair' => 'surface_tech_hidden_pair',
    'xWing' => 'X-Wing',
    'xyWing' => 'XY-Wing',
    'swordfish' => 'Swordfish',
    'answerReveal' => 'selectedCellHint',
    _ => 'hint',
  };
}

class ThemeLibraryResult {
  const ThemeLibraryResult(this.presets, this.selected);
  final Map<String, Map<String, dynamic>> presets;
  final Map<String, dynamic>? selected;
}

class ThemeLibraryDialog extends StatefulWidget {
  const ThemeLibraryDialog({
    super.key,
    required this.presets,
    required this.current,
  });
  final Map<String, Map<String, dynamic>> presets;
  final Map<String, dynamic> current;
  @override
  State<ThemeLibraryDialog> createState() => _ThemeLibraryDialogState();
}

class _ThemeLibraryDialogState extends State<ThemeLibraryDialog> {
  late Map<String, Map<String, dynamic>> presets;
  Map<String, dynamic>? selected;
  final name = TextEditingController();
  @override
  void initState() {
    super.initState();
    presets = readThemePresets(widget.presets);
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _save() {
    final key = name.text.trim();
    if (key.isEmpty ||
        key.length > 40 ||
        presets.length >= 20 ||
        presets.containsKey(key)) {
      return;
    }
    setState(() {
      presets[key] = Map.of(widget.current);
      name.clear();
    });
  }

  void _finish() =>
      Navigator.pop(context, ThemeLibraryResult(presets, selected));
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('surface_theme_library'.tr),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('surface_theme_library_help'.tr),
            for (final item in [
              ('surface_spring', 'spring', 0xffd5eedf),
              ('surface_summer', 'summer', 0xffd8e7ff),
              ('surface_autumn', 'autumn', 0xffffe2b5),
              ('surface_winter', 'winter', 0xffe0dcf8),
            ])
              ListTile(
                leading: CircleAvatar(backgroundColor: Color(item.$3)),
                title: Text(item.$1.tr),
                onTap: () {
                  selected = {
                    'color': item.$3,
                    'font': 'default',
                    'grid': 'classic',
                  };
                  _finish();
                },
              ),
            const Divider(),
            for (final item in presets.entries)
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(item.value['color'] as int),
                ),
                title: Text(item.key),
                onTap: () {
                  selected = Map.of(item.value);
                  _finish();
                },
                trailing: IconButton(
                  tooltip: 'surface_delete_theme'.tr,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => presets.remove(item.key)),
                ),
              ),
            TextField(
              controller: name,
              maxLength: 40,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(labelText: 'surface_theme_name'.tr),
            ),
            OutlinedButton(
              onPressed:
                  presets.length >= 20 ||
                      name.text.trim().isEmpty ||
                      presets.containsKey(name.text.trim())
                  ? null
                  : _save,
              child: Text('surface_save_theme'.tr),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('cancel'.tr),
        ),
        FilledButton(onPressed: _finish, child: Text('apply'.tr)),
      ],
    );
  }
}
