import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'engine/engine.dart';
import 'engine/hello.dart';
import 'ui/app.dart';
import 'ui/browse.dart';
import 'ui/home.dart';
import 'ui/live.dart';
import 'ui/logo.dart';
import 'ui/settings.dart';
import 'ui/whats_new.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, systemNavigationBarColor: bg));
  runApp(const JanalaApp());
}

class JanalaApp extends StatefulWidget {
  const JanalaApp({super.key});
  @override
  State<JanalaApp> createState() => _JanalaAppState();
}

class _JanalaAppState extends State<JanalaApp> {
  final ready = ValueNotifier<bool>(false);
  bool splash = true;

  @override
  void initState() {
    super.initState();
    () async {
      await Engine.init();
      AppState.load();
      ready.value = true;
      Engine.start();
    }();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (_, __, ___) => MaterialApp(
        title: 'Janala',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['HindSiliguri'],
          scaffoldBackgroundColor: bg,
          colorScheme: const ColorScheme.dark(primary: brand, secondary: amber, surface: ink900),
          snackBarTheme: const SnackBarThemeData(backgroundColor: ink700, contentTextStyle: TextStyle(color: Colors.white)),
          // bottom menu in Janala's colours: the chosen tab is a solid brand-red pill with a white icon
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: ink900,
            indicatorColor: brand,
            iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : Colors.white60, size: 24)),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => TextStyle(fontSize: 11, color: s.contains(WidgetState.selected) ? Colors.white : Colors.white60, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500),
            ),
          ),
        ),
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: splash ? Splash(key: const ValueKey('splash'), ready: ready, onDone: () => setState(() => splash = false)) : const Shell(key: ValueKey('shell')),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  final _pages = const [HomeScreen(), BrowseScreen(type: 'movie'), BrowseScreen(type: 'series'), LiveScreen(), SearchScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    Engine.scanDone.addListener(_done);
    // what's new in this update (once), then a quiet check for a newer version
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) WhatsNew.run(context);
      Hello.send(); // once a day: counted on the owner's admin page (random id + phone model)
    });
  }

  @override
  void dispose() {
    Engine.scanDone.removeListener(_done);
    super.dispose();
  }

  void _done() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      content: Row(children: [
        const Icon(Icons.check_circle_rounded, color: bdGreen),
        const SizedBox(width: 10),
        Expanded(child: Text(t('Scan complete — new movies & series are ready', 'স্ক্যান শেষ — নতুন মুভি আর সিরিজ দেখার জন্য তৈরি'))),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back on another tab goes Home first, then leaves the app
      canPop: tab == 0,
      onPopInvokedWithResult: (did, _) {
        if (!did) setState(() => tab = 0);
      },
      child: Scaffold(
        body: IndexedStack(index: tab, children: _pages),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          height: 66,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: t('Home', 'হোম')),
            NavigationDestination(icon: const Icon(Icons.movie_outlined), selectedIcon: const Icon(Icons.movie_rounded), label: t('Movies', 'মুভি')),
            NavigationDestination(icon: const Icon(Icons.tv_outlined), selectedIcon: const Icon(Icons.tv_rounded), label: t('Series', 'সিরিজ')),
            NavigationDestination(icon: const Icon(Icons.live_tv_outlined), selectedIcon: const Icon(Icons.live_tv_rounded), label: t('Live TV', 'লাইভ')),
            NavigationDestination(icon: const Icon(Icons.search_rounded), selectedIcon: const Icon(Icons.search_rounded), label: t('Search', 'খুঁজুন')),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings_rounded), label: t('Settings', 'সেটিংস')),
          ],
        ),
      ),
    );
  }
}
