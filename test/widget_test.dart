import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockin/logo.dart';
import 'package:lockin/main.dart';
import 'package:lockin/model.dart';
import 'package:provider/provider.dart';

void main() {
  test('Quick block persists independent lists and exact expiration', () {
    final config = Config()
      ..blocked.add('video')
      ..allowed.add('maps')
      ..full = true
      ..until = 10001
      ..theme = ThemeMode.dark
      ..schedules.add(Schedule()..name = 'Sleep');
    final restored = Config(jsonDecode(jsonEncode(config)));
    expect(restored.selected, {'maps'});
    restored.full = false;
    expect(restored.selected, {'video'});
    expect(restored.theme, ThemeMode.dark);
    expect(restored.schedules.single.name, 'Sleep');
    expect(restored.secondsLeft(DateTime.fromMillisecondsSinceEpoch(10000)), 1);
    expect(restored.secondsLeft(DateTime.fromMillisecondsSinceEpoch(10001)), 0);
  });

  test('Sunday overnight belongs to Sunday and ends exclusively', () {
    final s = Schedule()
      ..start = 1320
      ..end = 420
      ..days = {7};
    final monday = DateTime(2026, 1, 5, 6);
    expect(s.windows(monday).first.from, DateTime(2026, 1, 4, 22));
    expect(
      s.windows(monday.add(const Duration(hours: 1))).first.from,
      DateTime(2026, 1, 11, 22),
    );
    s.enabled = false;
    expect(s.windows(monday), isEmpty);
  });

  testWidgets('Onboarding, app selection, start, stop and save schedule', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var saved = '{}';
    var enabled = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'connected':
          return enabled;
        case 'save':
          saved = call.arguments;
          return null;
        case 'apps':
          return [
            {'name': 'Video', 'id': 'sample.video'},
          ];
        case 'load':
          return saved;
        default:
          throw StateError(call.method);
      }
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = await FocusStore.load();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(value: store, child: const LockIn()),
    );
    Future<void> tap(String label) async {
      await tester.pumpAndSettle();
      final finder = find.text(label);
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          150,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 10,
        );
      }
      expect(finder, findsOneWidget, reason: label);
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    expect(find.byType(LockInLogo), findsOneWidget);
    await tap('Set up later');
    expect(find.byType(LockInLogo), findsOneWidget);
    expect(find.text('Blocking is off'), findsOneWidget);
    enabled = true;
    await store.checkService();
    await tester.pumpAndSettle();
    await tap('Apps to block');
    await tap('Video');
    await tap('Done  (1)');
    await tap('15m');
    await tap('Start focus');
    expect(Config(jsonDecode(saved)).running, isTrue);
    expect(find.text('End focus'), findsOneWidget);
    await tap('End focus');
    await tester.tap(find.text('End focus').last);
    await tester.pumpAndSettle();
    expect(Config(jsonDecode(saved)).running, isFalse);
    await tap('Schedules');
    await tap('New schedule');
    await tester.enterText(find.byType(TextFormField).first, 'Read');
    await tap('Save schedule');
    expect(Config(jsonDecode(saved)).schedules.single.name, 'Read');
    await tap('Settings');
    await tap('Dark');
    expect(Config(jsonDecode(saved)).theme, ThemeMode.dark);
    await tester.pumpWidget(const SizedBox());
  });
}
