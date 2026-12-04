import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'router.dart';
import 'settings.dart';
import 'theme.dart';

class LearivoApp extends ConsumerWidget {
  const LearivoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(appearanceProvider);
    return MaterialApp.router(
      title: 'Learivo',
      debugShowCheckedModeBanner: false,
      routerConfig: appRouter,
      theme: buildTheme(look.theme, Brightness.light),
      darkTheme: buildTheme(look.theme, Brightness.dark),
      themeMode: look.mode,
    );
  }
}
