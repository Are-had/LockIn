// Run with flutter test tool/screens.dart from the project root.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lockin/main.dart';
import 'package:lockin/model.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets(
    'Render README screenshots from the actual pages with sample data',
    (tester) async {
      tester.view.physicalSize = const Size(824, 1760);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final folder = Platform.environment['FLUTTER_ROOT']!;
      await tester.runAsync(() async {
        for (final family in ['Roboto', 'MaterialIcons']) {
          final loader = FontLoader(family);
          for (final name
              in family == 'Roboto'
                  ? [
                      'Roboto-Light.ttf',
                      'Roboto-Regular.ttf',
                      'Roboto-Medium.ttf',
                      'Roboto-Bold.ttf',
                    ]
                  : ['MaterialIcons-Regular.otf']) {
            final bytes = await File(
              '$folder/bin/cache/artifacts/material_fonts/$name',
            ).readAsBytes();
            loader.addFont(Future.value(ByteData.sublistView(bytes)));
          }
          await loader.load();
        }
      });
      final config = Config()
        ..welcomed = true
        ..blocked = {'video', 'news', 'social'}
        ..minutes = 45;
      final store = FocusStore(config)
        ..connected = true
        ..usageAccess = true;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'report') {
          final week = [138, 93, 170, 83, 115, 131, 75];
          return {
            'access': true,
            'days': [
              for (var i = 0; i < 7; i++)
                {
                  'day': i + 1,
                  'screen': week[i] * 60000,
                  'focus': 5400000,
                  'attempts': 7,
                  'completed': 2,
                  'unlocks': 14,
                  'apps': [
                    {'name': 'Maps', 'id': 'maps', 'ms': 1800000, 'opens': 4},
                    {
                      'name': 'YouTube',
                      'id': 'video',
                      'ms': 600000,
                      'opens': 3,
                    },
                  ],
                },
            ],
            'names': {'video': 'YouTube'},
          };
        }
        if (call.method == 'available') {
          return [
            {'name': 'Clock', 'id': 'clock'},
            {'name': 'Files', 'id': 'files'},
            {'name': 'Maps', 'id': 'maps'},
          ];
        }
        if (call.method == 'apps') return <Map>[];
        return null;
      });
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ChangeNotifierProvider.value(
            value: store,
            child: const LockIn(),
          ),
        ),
      );
      Future<void> capture(String name) async {
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('docs/$name.png').writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.runAsync(() async {
        await precacheImage(
          const ResizeImage(AssetImage('lockin.png'), width: 72),
          key.currentContext!,
        );
      });
      await capture('home');
      config.until = DateTime.now()
          .add(const Duration(minutes: 28, seconds: 36))
          .millisecondsSinceEpoch;
      await store.save();
      await capture('focus');
      config.full = true;
      config.allowed = {'clock', 'files', 'maps'};
      await store.save();
      await capture('full-phone');
      config.full = false;
      config.allowed.clear();
      config.until = 0;
      await store.save();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Schedules'));
      config.schedules.addAll([
        Schedule()
          ..name = 'Deep work'
          ..blocked = {'video', 'news', 'social'}
          ..start = 540
          ..end = 690,
        Schedule()
          ..name = 'Reading'
          ..enabled = DateTime.now().hour != 20
          ..full = true
          ..allowed = {'maps', 'books'}
          ..start = 1200
          ..end = 1260
          ..days = {1, 2, 3, 4, 5, 6, 7},
        Schedule()
          ..name = 'Sleep'
          ..full = true
          ..start = 1320
          ..end = 420
          ..days = {1, 2, 3, 4, 5, 6, 7}
          ..enabled = false,
      ]);
      await capture('schedules');
      config.limits = {'video': 30};
      await tester.tap(find.text('Statistics'));
      await capture('statistics');
      await tester.pumpWidget(const SizedBox());
    },
  );
}
