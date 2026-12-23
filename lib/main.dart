import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'home.dart';
import 'model.dart';
import 'schedules.dart';
import 'settings.dart';
import 'statistics.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(
      ChangeNotifierProvider.value(
        value: await FocusStore.load(),
        child: const LockIn(),
      ),
    );
  } catch (_) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: FilledButton(
              onPressed: main,
              child: const Text('Could not load LockIn. Retry'),
            ),
          ),
        ),
      ),
    );
  }
}

ThemeData style(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? const Color(0xff101915) : const Color(0xfff7f9f7);
  final card = dark ? const Color(0xff1a2923) : Colors.white;
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff155544),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xffa8d5ba) : const Color(0xff155544),
        onSurface: dark ? const Color(0xffedf6ef) : const Color(0xff182e27),
        surface: bg,
        surfaceContainer: card,
        secondaryContainer: dark
            ? const Color(0xff284f40)
            : const Color(0xffd7efdf),
        onSecondaryContainer: dark
            ? const Color(0xffd7efdf)
            : const Color(0xff124534),
        outline: dark ? const Color(0xff627c70) : const Color(0xffbdcec4),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    scaffoldBackgroundColor: bg,
    cardTheme: CardThemeData(
      color: card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: .5)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        textStyle: const TextStyle(
          fontFamily: "Roboto",
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 72,
      backgroundColor: card,
      indicatorColor: colors.secondaryContainer,
    ),
  );
}

class LockIn extends StatelessWidget {
  const LockIn({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LockIn',
    scaffoldMessengerKey: notices,
    debugShowCheckedModeBanner: false,
    theme: style(Brightness.light),
    darkTheme: style(Brightness.dark),
    themeMode: context.select<FocusStore, ThemeMode>((s) => s.config.theme),
    home: const Shell(),
  );
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int index = 0;
  Timer? check;
  late final Timer pulse;
  String last = '';
  Future<void> openFocusPage() async {
    final page = await channel.invokeMethod<String>('focusPage');
    if (!mounted || (page != '@settings' && page != '@statistics')) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() => index = page == '@settings' ? 3 : 2);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<FocusStore>().fullLocked) openFocusPage();
    });
    pulse = Timer.periodic(const Duration(seconds: 1), (_) {
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final store = context.read<FocusStore>();
      final now = DateTime.now();
      final state =
          '${now.day}:${now.hour}:${now.minute}:${store.locked}:${store.paused}:${store.detox}:${store.config.running}';
      if (last != state) {
        if (last.isNotEmpty) store.checkService();
        last = state;
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    check?.cancel();
    if (state == AppLifecycleState.resumed) {
      final store = context.read<FocusStore>();
      store.checkService();
      if (store.fullLocked) openFocusPage();
      check = Timer(const Duration(seconds: 2), store.checkService);
    }
  }

  @override
  void dispose() {
    check?.cancel();
    pulse.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<FocusStore>();
    if (!store.config.welcomed) return const Welcome();
    final restricted = store.fullLocked;
    if (index == 0 || (restricted && index == 1)) {
      return Home(onNavigate: (i) => setState(() => index = i));
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(
              children: [
                if (!store.connected && index != 3)
                  Material(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: ListTile(
                      title: const Text('Blocking is off'),
                      subtitle: const Text('Enable LockIn in Accessibility'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: store.permissions,
                    ),
                  ),
                Expanded(
                  child: [
                    const SizedBox.shrink(),
                    const Schedules(),
                    const Statistics(),
                    const Settings(),
                  ][index],
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: restricted ? index - 1 : index,
        onDestinationSelected: (i) =>
            setState(() => index = restricted && i > 0 ? i + 1 : i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          if (!restricted)
            const NavigationDestination(
              icon: Icon(Icons.calendar_today_outlined),
              selectedIcon: Icon(Icons.calendar_month_rounded),
              label: 'Schedules',
            ),
          const NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Statistics',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
