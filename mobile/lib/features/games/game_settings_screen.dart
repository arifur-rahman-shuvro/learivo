import 'package:material_ui/material_ui.dart';

import 'game_settings.dart';

/// Sound, vibration, paddle sensitivity and table colour for the games.
class GameSettingsScreen extends StatelessWidget {
  const GameSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final fb = GameFeedback.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Game settings')),
      body: ValueListenableBuilder<GameSettings>(
        valueListenable: fb.settings,
        builder: (context, s, _) => ListView(padding: const EdgeInsets.all(16), children: [
          SwitchListTile(
            key: const Key('gs-sound'),
            title: const Text('Sound'),
            subtitle: const Text('Off by default. Plays the phone\'s own click sound, so it follows the phone\'s touch sound setting and volume.'),
            value: s.sound,
            onChanged: (v) {
              fb.update(s.copyWith(sound: v));
              if (v) fb.tap();
            },
          ),
          SwitchListTile(
            key: const Key('gs-vibration'),
            title: const Text('Vibration'),
            subtitle: const Text('A short buzz for hits, points and crashes.'),
            value: s.vibration,
            onChanged: (v) {
              fb.update(s.copyWith(vibration: v));
              if (v) fb.point();
            },
          ),
          const Divider(),
          Text('Mini table tennis', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Paddle sensitivity: ${s.sensitivity.toStringAsFixed(2)}'),
          Slider(
            key: const Key('gs-sensitivity'),
            min: GameSettings.minSensitivity,
            max: GameSettings.maxSensitivity,
            divisions: 16,
            value: s.sensitivity,
            label: s.sensitivity.toStringAsFixed(2),
            onChanged: (v) => fb.update(s.copyWith(sensitivity: v)),
          ),
          const Text('Higher means a small finger movement moves the paddle further.'),
          const SizedBox(height: 16),
          const Text('Table colour'),
          const SizedBox(height: 8),
          SegmentedButton<TableColour>(
            key: const Key('gs-table'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: TableColour.blue, label: Text('Blue')),
              ButtonSegment(value: TableColour.green, label: Text('Green')),
              ButtonSegment(value: TableColour.red, label: Text('Red')),
            ],
            selected: {s.table},
            onSelectionChanged: (v) => fb.update(s.copyWith(table: v.first)),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            key: const Key('gs-reset'),
            onPressed: () => fb.update(const GameSettings()),
            child: const Text('Reset to defaults'),
          ),
        ]),
      ),
    );
  }
}
