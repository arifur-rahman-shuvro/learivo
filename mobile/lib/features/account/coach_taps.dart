import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/routes.dart';
import '../../platform/notifier.dart';

/// Where a Coach message goes when the student taps it.
String? coachLocation(String payload) {
  if (payload == 'revision') return Routes.reviewSession;
  if (payload == 'insights') return '/progress';
  if (payload == 'quick' || payload.startsWith('weak:')) return '/practice';
  return null;
}

/// Opens the right screen when a Coach message is tapped, also when the tap started the app.
class CoachTaps extends ConsumerStatefulWidget {
  const CoachTaps({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<CoachTaps> createState() => _CoachTapsState();
}

class _CoachTapsState extends ConsumerState<CoachTaps> {
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    final alerts = ref.read(notifierProvider);
    _sub = alerts.taps.listen(_go, onError: (_) {});
    alerts.launchPayload().then((p) {
      if (p != null) _go(p);
    }, onError: (_) {});
  }

  void _go(String payload) {
    try {
      final loc = coachLocation(payload);
      if (loc == null || !mounted) return;
      final router = ref.read(routerProvider);
      if (loc == Routes.reviewSession) {
        router.go('/review');
        router.push(loc);
      } else {
        router.go(loc);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
