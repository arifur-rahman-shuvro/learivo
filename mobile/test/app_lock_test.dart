import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:learivo/app/app_lock.dart';
import 'package:learivo/data/db/app_database.dart';
import 'package:learivo/data/providers.dart';
import 'package:learivo/platform/device_auth.dart';
import 'package:material_ui/material_ui.dart';

class FakeAuth2 implements DeviceAuth {
  bool supported = true, pass = true;
  int asked = 0;
  @override
  Future<bool> isSupported() async => supported;
  @override
  Future<bool> authenticate(String reason) async {
    asked++;
    return pass;
  }
}

void main() {
  late AppDatabase db;
  late FakeAuth2 auth;
  ProviderContainer make() {
    final c = ProviderContainer(overrides: [databaseProvider.overrideWithValue(db), deviceAuthProvider.overrideWithValue(auth)]);
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    auth = FakeAuth2();
  });
  tearDown(() => db.close());

  test('quick returns are not locked again; a long absence is', () {
    final t = DateTime(2026, 12, 7, 9);
    expect(shouldRelock(null, t), isFalse);
    expect(shouldRelock(t, t.add(const Duration(seconds: 29))), isFalse);
    expect(shouldRelock(t, t.add(const Duration(seconds: 30))), isTrue);
  });

  test('by default there is no lock and the app opens straight away', () async {
    final c = make();
    c.read(appLockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final s = c.read(appLockProvider);
    expect([s.loaded, s.enabled, s.covered], [true, false, false]);
  });

  test('turning it on needs a phone screen lock and a successful unlock, and the choice is kept', () async {
    final c = make();
    c.read(appLockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final ctl = c.read(appLockProvider.notifier);

    auth.supported = false;
    expect(await ctl.setEnabled(true), LockToggle.notSupported);
    expect(c.read(appLockProvider).enabled, isFalse);

    auth.supported = true;
    auth.pass = false;
    expect(await ctl.setEnabled(true), LockToggle.refused);
    expect(c.read(appLockProvider).enabled, isFalse);

    auth.pass = true;
    expect(await ctl.setEnabled(true), LockToggle.done);
    expect(c.read(appLockProvider).covered, isFalse, reason: 'just proved it is you');

    // A new start of the app: covered until unlocked.
    final again = make();
    again.read(appLockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(again.read(appLockProvider).covered, isTrue);
    auth.pass = false;
    expect(await again.read(appLockProvider.notifier).unlock(), isFalse);
    expect(again.read(appLockProvider).covered, isTrue);
    auth.pass = true;
    expect(await again.read(appLockProvider.notifier).unlock(), isTrue);
    expect(again.read(appLockProvider).covered, isFalse);
  });

  test('away for a while locks again; a short trip does not; turning it off asks first', () async {
    final c = make();
    c.read(appLockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final ctl = c.read(appLockProvider.notifier);
    await ctl.setEnabled(true);
    final t = DateTime(2026, 12, 7, 9);
    ctl.onLeft(t);
    ctl.onBack(t.add(const Duration(seconds: 5)));
    expect(c.read(appLockProvider).covered, isFalse);
    ctl.onLeft(t);
    ctl.onBack(t.add(const Duration(minutes: 2)));
    expect(c.read(appLockProvider).covered, isTrue);
    await ctl.unlock();

    auth.pass = false;
    expect(await ctl.setEnabled(false), LockToggle.refused);
    expect(c.read(appLockProvider).enabled, isTrue, reason: 'someone holding the phone cannot just switch it off');
    auth.pass = true;
    expect(await ctl.setEnabled(false), LockToggle.done);
    expect(c.read(appLockProvider).enabled, isFalse);
  });

  testWidgets('the lock screen covers the app and the Unlock button opens it', (tester) async {
    final c = make();
    c.read(appLockProvider);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.runAsync(() => c.read(appLockProvider.notifier).setEnabled(true));
    // Pretend the app was just started: locked.
    auth.pass = false;
    c.read(appLockProvider.notifier).onLeft(DateTime(2026, 12, 7));
    c.read(appLockProvider.notifier).onBack(DateTime(2026, 12, 8));
    await tester.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: const MaterialApp(home: LockGate(child: Scaffold(body: Text('Secret questions')))),
    ));
    await tester.pump();
    await tester.pump();
    expect(find.text('Learivo is locked'), findsOneWidget);
    expect(auth.asked, greaterThan(2), reason: 'it asks for the fingerprint by itself when shown');

    auth.pass = true;
    await tester.tap(find.byKey(const Key('unlock')));
    await tester.pump();
    await tester.pump();
    expect(find.text('Learivo is locked'), findsNothing);
    expect(find.text('Secret questions'), findsOneWidget);
  });
}
