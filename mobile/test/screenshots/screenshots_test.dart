// Takes real pictures of main screens in several themes so they can be looked at (CI uploads them).
// These are pictures to look at, not pass/fail comparisons: nothing here fails on how a screen looks.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/theme.dart';
import 'package:learivo/data/ai_settings.dart';
import 'package:learivo/data/book_files.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/features/auth/auth_repository.dart';
import 'package:learivo/features/account/account_screen.dart';
import 'package:learivo/features/books/books_screen.dart';
import 'package:learivo/features/focus/focus_screen.dart';
import 'package:learivo/features/practice/practice_screen.dart';
import 'package:learivo/features/progress/progress_screen.dart';
import 'package:learivo/features/review/review_screen.dart';
import 'package:learivo/features/auth/login_screen.dart';
import 'package:learivo/features/games/games_screen.dart';
import 'package:learivo/features/home/home_screen.dart';
import 'package:learivo/features/study/study_screen.dart';
import 'package:learivo/features/transfer/ai_connection_screen.dart';
import 'package:learivo/features/transfer/prompt_maker_screen.dart';
import 'package:learivo/platform/home_widget.dart';
import 'package:learivo/sync/sync_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../fake_auth.dart';
import '../sync/fake_remote.dart';

class _NoKeys implements AiKeyStore {
  @override
  Future<AiSettings> load() async => AiSettings.empty;
  @override
  Future<void> save(AiSettings s) async {}
}

class _NoFiles implements BookFiles {
  @override
  Future<void> write(String id, Uint8List bytes) async {}
  @override
  Future<String?> pathOf(String id) async => null;
  @override
  Future<void> delete(String id) async {}
}

class _NoWidget implements HomeWidgetService {
  @override
  Future<void> publish(s) async {}
  @override
  Future<void> clear() async {}
}

Future<void> _loadRoboto() async {
  final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final icons = File('$fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final l = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await l.load();
  }
  // The app's own bundled fonts (flutter test does not load pubspec fonts for plain family names here).
  final byFamily = <String, List<File>>{};
  for (final f in Directory('assets/fonts').listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    byFamily.putIfAbsent(name.split('-').first, () => []).add(f);
  }
  for (final e in byFamily.entries) {
    final loader = FontLoader(e.key);
    for (final f in e.value) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
  }
  final root = Platform.environment['FLUTTER_ROOT'];
  final candidates = [
    if (root != null) '$root/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
    '${Platform.environment['HOME']}/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf',
  ];
  for (final f in candidates) {
    final file = File(f);
    if (file.existsSync()) {
      final loader = FontLoader('Roboto')..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
      await loader.load();
      return;
    }
  }
}

void main() {
  final shot = GlobalKey();
  late AppDatabase db;

  setUpAll(_loadRoboto);
  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'study': () => const StudyScreen(),
    'games': () => const GamesScreen(),
    'prompt-maker': () => const PromptMakerScreen(),
    'ai-connection': () => const AiConnectionScreen(),
    'practice': () => const PracticeScreen(),
    'review': () => const ReviewScreen(),
    'progress': () => const ProgressScreen(),
    'focus': () => const FocusScreen(),
    'books': () => const BooksScreen(),
    'login': () => const LoginScreen(),
    'account': () => const AccountScreen(),
  };
  final looks = <(String, LearivoTheme, Brightness)>[
    ('default-light', LearivoTheme.defaultTheme, Brightness.light),
    ('default-dark', LearivoTheme.defaultTheme, Brightness.dark),
    ('forest-light', LearivoTheme.forest, Brightness.light),
    ('space-dark', LearivoTheme.space, Brightness.dark),
    ('amoled-dark', LearivoTheme.amoled, Brightness.dark),
  ];

  for (final s in screens.entries) {
    for (final l in looks) {
      testWidgets('${s.key} / ${l.$1}', (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(FakeAuth(user: 'u1')),
            databaseProvider.overrideWithValue(db),
            questionsRemoteProvider.overrideWithValue(FakeRemote()..offline = true),
            aiKeyStoreProvider.overrideWithValue(_NoKeys()),
            homeWidgetProvider.overrideWithValue(_NoWidget()),
            bookFilesProvider.overrideWithValue(_NoFiles()),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(l.$2, Brightness.light),
            darkTheme: buildTheme(l.$2, Brightness.dark),
            themeMode: l.$3 == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
            home: RepaintBoundary(key: shot, child: s.value()),
          ),
        ));
        await tester.pump(const Duration(milliseconds: 200));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
        await tester.pump(const Duration(milliseconds: 200));
        final bytes = await tester.runAsync(() async {
          final boundary = shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          return data!.buffer.asUint8List();
        });
        final dir = Directory('build/screenshots')..createSync(recursive: true);
        File('${dir.path}/${s.key}__${l.$1}.png').writeAsBytesSync(bytes!);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
