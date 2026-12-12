import 'dart:ui';

import 'features/games/game_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'app/settings.dart';
import 'core/config.dart';
import 'core/logging.dart';

Future<void> _start() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    errorReporter.report(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    errorReporter.report(error, stack);
    return true;
  };
  await Supabase.initialize(url: AppConfig.supabaseUrl, publishableKey: AppConfig.supabaseKey);
  final look = await PrefsAppearanceStore().load();
  await GameFeedback.instance.load();
  runApp(ProviderScope(overrides: [appearanceInitialProvider.overrideWithValue(look)], child: const LearivoApp()));
}

Future<void> main() async {
  if (AppConfig.sentryDsn.isEmpty) {
    await _start();
    return;
  }
  await SentryFlutter.init(
    (options) {
      options.dsn = AppConfig.sentryDsn;
      options.sendDefaultPii = false;
      options.tracesSampleRate = 0;
    },
    appRunner: () async {
      errorReporter.sink = (e, s) => Sentry.captureException(e, stackTrace: s);
      await _start();
    },
  );
}
