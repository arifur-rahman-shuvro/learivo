import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../features/auth/auth_repository.dart';
import '../features/auth/login_screen.dart';
import 'app_lock.dart';
import 'share_receiver.dart';
import 'router.dart';
import 'settings.dart';
import '../features/account/coach_taps.dart';
import 'theme.dart';

class LearivoApp extends ConsumerWidget {
  const LearivoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(appearanceProvider);
    final user = ref.watch(userIdProvider);
    final theme = buildTheme(look.theme, Brightness.light);
    final dark = buildTheme(look.theme, Brightness.dark);

    if (user.isLoading) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: dark,
        themeMode: look.mode,
        home: const Scaffold(body: Center(child: CircularProgressIndicator())),
      );
    }
    if (user.value == null) {
      return MaterialApp(
        title: 'Learivo',
        debugShowCheckedModeBanner: false,
        theme: theme,
        darkTheme: dark,
        themeMode: look.mode,
        home: const LoginScreen(),
      );
    }
    return MaterialApp.router(
      title: 'Learivo',
      debugShowCheckedModeBanner: false,
      routerConfig: ref.watch(routerProvider),
      theme: theme,
      darkTheme: dark,
      themeMode: look.mode,
      builder: (context, child) => LockGate(child: ShareReceiver(child: CoachTaps(child: child ?? const SizedBox()))),
    );
  }
}
