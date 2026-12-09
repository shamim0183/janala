import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'engine/engine.dart';
import 'engine/hello.dart';
import 'engine/sync.dart';
import 'ui/app.dart';
import 'ui/browse.dart';
import 'ui/home.dart';
import 'ui/live.dart';
import 'ui/logo.dart';
import 'ui/settings.dart';
import 'ui/post_popup.dart';
import 'ui/sync_ui.dart';
import 'features/supporter/presentation/supporter_thank_you_dialog.dart';
import 'ui/whats_new.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  if (isDesktop) await windowManager.ensureInitialized(); // real full screen in the player
  await AppState.detectTv();
  Engine.tv = AppState.tv;
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(statusBarColor: Colors.transparent, systemNavigationBarColor: bg));
  runApp(const ProviderScope(child: JanalaApp()));
}

/// TV remote / keyboard: focus the next thing and glide it to the middle of the screen
/// (one short scroll — not a jump to the edge followed by a second scroll)
void _focusAndCenter(FocusNode node, {ScrollPositionAlignmentPolicy? alignmentPolicy, double? alignment, Duration? duration, Curve? curve}) {
  node.requestFocus();
  final c = node.context;
  if (c != null) Scrollable.ensureVisible(c, alignment: 0.5, duration: const Duration(milliseconds: 140), curve: Curves.easeOut);
}

WidgetStateProperty<BorderSide?> _ring(Color c) =>
    WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? BorderSide(color: c, width: 3) : null);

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
      SyncEngine.init();
      ready.value = true;
      Engine.start();
    }();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current]),
      builder: (_, __) {
        final th = AppTheme.spec;
        return MaterialApp(
        // PC: rows and lists can be dragged with the mouse too (Flutter allows only touch by default)
        scrollBehavior: const MaterialScrollBehavior().copyWith(dragDevices: PointerDeviceKind.values.toSet()),
        title: 'Janala',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['HindSiliguri'],
          scaffoldBackgroundColor: th.bg,
          colorScheme: ColorScheme.dark(primary: th.accent, secondary: amber, surface: th.ink900),
          // the TV remote / keyboard: whatever is selected gets a clear white ring
          focusColor: Colors.white.withValues(alpha: 0.18),
          filledButtonTheme: FilledButtonThemeData(style: ButtonStyle(side: _ring(th.accent))),
          outlinedButtonTheme: OutlinedButtonThemeData(style: ButtonStyle(side: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? const BorderSide(color: Colors.white, width: 3) : null))),
          textButtonTheme: TextButtonThemeData(style: ButtonStyle(side: _ring(Colors.white))),
          iconButtonTheme: IconButtonThemeData(style: ButtonStyle(side: _ring(Colors.white))),
          chipTheme: const ChipThemeData(side: BorderSide.none),
          snackBarTheme: SnackBarThemeData(backgroundColor: th.ink700, contentTextStyle: const TextStyle(color: Colors.white)),
          // bottom menu in Janala's colours: the chosen tab is a solid accent pill with a white icon
          navigationBarTheme: NavigationBarThemeData(
            backgroundColor: th.ink900,
            indicatorColor: th.accent,
            iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : Colors.white60, size: 24)),
            labelTextStyle: WidgetStateProperty.resolveWith(
              (s) => TextStyle(fontSize: 11, color: s.contains(WidgetState.selected) ? Colors.white : Colors.white60, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500),
            ),
          ),
        ),
        // the remote's OK / centre button works like Enter everywhere
        builder: (context, child) => FocusTraversalGroup(policy: ReadingOrderTraversalPolicy(requestFocusCallback: _focusAndCenter), child: child!),
        shortcuts: {...WidgetsApp.defaultShortcuts, const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent()},
        home: AnimatedSwitcher(
          duration: const Duration(milliseconds: 450),
          child: splash ? Splash(key: const ValueKey('splash'), ready: ready, onDone: () => setState(() => splash = false)) : const Shell(key: ValueKey('shell')),
        ),
      );
      },
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  final _pages = const [HomeScreen(), BrowseScreen(type: 'movie'), BrowseScreen(type: 'series'), LiveScreen(), SearchScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Engine.scanDone.addListener(_done);
    SyncEngine.pairNotice.addListener(_onPairNotice);
    SyncEngine.supporter.addListener(_onSupporterChanged);
    // what's new in this update (once), then a quiet check for a newer version
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (SyncEngine.pairNotice.value != null) _onPairNotice();
        WhatsNew.run(context).then((_) {
          if (!mounted) return;
          Posts.start(context);
          Future<void>.delayed(const Duration(seconds: 2), () {
            if (!mounted) return;
            if (SyncEngine.isSupporterActive) {
              SupporterThankYou.maybeShow(context);
            } else {
              SupportPopup.maybeShow(context);
            }
          });
        });
      }
      Hello.send(); // once a day: counted on the owner's admin page (random id + phone model)
    });
  }

  void _onSupporterChanged() {
    if (!mounted || !SyncEngine.isSupporterActive) return;
    SupporterThankYou.maybeShow(context);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SyncEngine.checkDeepLink();
      if (SyncEngine.paired.value) SyncEngine.pull();
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      if (SyncEngine.paired.value) SyncEngine.pushNow();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Engine.scanDone.removeListener(_done);
    SyncEngine.pairNotice.removeListener(_onPairNotice);
    SyncEngine.supporter.removeListener(_onSupporterChanged);
    super.dispose();
  }

  void _onPairNotice() {
    final n = SyncEngine.pairNotice.value;
    if (!mounted || n == null) return;
    SyncEngine.pairNotice.value = null;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: n.$1 ? const Color(0xFF065F46) : const Color(0xFF991B1B),
      duration: const Duration(seconds: 4),
      content: Row(children: [
        Icon(n.$1 ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(n.$2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
      ]),
    ));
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
      child: LayoutBuilder(builder: (context, box) {
        final items = [
          (Icons.home_outlined, Icons.home_rounded, t('Home', 'হোম')),
          (Icons.movie_outlined, Icons.movie_rounded, t('Movies', 'মুভি')),
          (Icons.tv_outlined, Icons.tv_rounded, t('Series', 'সিরিজ')),
          (Icons.live_tv_outlined, Icons.live_tv_rounded, t('Live TV', 'লাইভ')),
          (Icons.search_rounded, Icons.search_rounded, t('Search', 'খুঁজুন')),
          (Icons.settings_outlined, Icons.settings_rounded, t('Settings', 'সেটিংস')),
        ];
        final body = Stack(children: [
          IndexedStack(index: tab, children: [
            for (var i = 0; i < _pages.length; i++) ExcludeFocus(excluding: i != tab, child: _pages[i]),
          ]),
          ThemePreviewBanner(
            onUnlock: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
          ),
        ]);
        // a wide window (PC, tablet): the menu sits on the left, like Netflix on a computer
        if (box.maxWidth >= 900) {
          return Scaffold(
            body: Row(children: [
              NavigationRail(
                backgroundColor: AppTheme.surface900,
                selectedIndex: tab,
                onDestinationSelected: (i) => setState(() => tab = i),
                labelType: NavigationRailLabelType.all,
                indicatorColor: AppTheme.accent,
                minWidth: 88,
                groupAlignment: -0.85,
                leading: Padding(
                  padding: const EdgeInsets.only(top: 18, bottom: 22),
                  child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/icon.png', width: 44, height: 44)),
                ),
                selectedIconTheme: const IconThemeData(color: Colors.white, size: 26),
                unselectedIconTheme: const IconThemeData(color: Colors.white60, size: 24),
                selectedLabelTextStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5),
                unselectedLabelTextStyle: const TextStyle(color: Colors.white60, fontSize: 12.5),
                destinations: [for (final (o, f, l) in items) NavigationRailDestination(icon: Icon(o), selectedIcon: Icon(f), label: Text(l))],
                trailing: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => SupportPopup.show(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2136E).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2136E).withValues(alpha: 0.55)),
                      ),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.favorite_rounded, color: Color(0xFFFF4D94), size: 22),
                        const SizedBox(height: 2),
                        Text(t('Support', 'সাপোর্ট'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1, thickness: 1, color: Colors.white10),
              Expanded(child: body),
            ]),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            height: 66,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: [for (final (o, f, l) in items) NavigationDestination(icon: Icon(o), selectedIcon: Icon(f), label: l)],
          ),
        );
      }),
    );
  }
}
