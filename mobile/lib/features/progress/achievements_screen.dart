import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';
import '../../domain/goals.dart';
import '../../sync/sync_controller.dart';

/// Milestones worked out from your own finished sessions. Nothing is shared with anyone.
class AchievementsScreen extends ConsumerStatefulWidget {
  const AchievementsScreen({super.key});
  @override
  ConsumerState<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends ConsumerState<AchievementsScreen> {
  List<Achievement>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await ref.read(statsRepositoryProvider).load();
    final list = achievements(data.facts, data.sessions);
    if (mounted) setState(() => _list = list);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncControllerProvider.select((s) => s.generation), (_, _) => _load());
    final list = _list;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text('${list.where((a) => a.earned).length} of ${list.length} earned', style: text.titleMedium),
              const SizedBox(height: 8),
              for (final a in list)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Icon(a.earned ? Icons.emoji_events : Icons.emoji_events_outlined,
                          color: a.earned ? Theme.of(context).colorScheme.primary : null),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(a.title, style: text.titleSmall),
                          Text(a.description, style: text.bodySmall),
                          if (!a.earned) ...[
                            const SizedBox(height: 6),
                            LinearProgressIndicator(value: (a.current / a.target).clamp(0.0, 1.0).toDouble()),
                            Text('${a.current is int ? a.current : (a.current as double).toStringAsFixed(0)} of ${a.target}', style: text.labelSmall),
                          ] else
                            Text('Earned', style: text.labelSmall),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]),
    );
  }
}
