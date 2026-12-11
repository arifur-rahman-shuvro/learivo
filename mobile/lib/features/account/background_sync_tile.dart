import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/providers.dart';

/// Account: lets the student turn background sync off.
class BackgroundSyncTile extends ConsumerStatefulWidget {
  const BackgroundSyncTile({super.key});
  @override
  ConsumerState<BackgroundSyncTile> createState() => _BackgroundSyncTileState();
}

class _BackgroundSyncTileState extends ConsumerState<BackgroundSyncTile> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    ref.read(backgroundSyncProvider).enabled().then((v) {
      if (mounted) setState(() => _on = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      key: const Key('bg-sync-switch'),
      contentPadding: EdgeInsets.zero,
      title: const Text('Sync in the background'),
      subtitle: const Text('Sends and brings down changes every few hours while the app is closed, when the phone has internet. '
          'The phone decides the exact time, and may delay it to save battery.'),
      value: _on ?? true,
      onChanged: _on == null
          ? null
          : (v) async {
              setState(() => _on = v);
              await ref.read(backgroundSyncProvider).setEnabled(v);
            },
    );
  }
}
