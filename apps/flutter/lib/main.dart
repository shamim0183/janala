// Start of Janala Next: opens the engine, then draws the frame around the pages (menu, remote and keyboard keys,
// Back, the restricted-device screen).
// মেনুর আইটেম আর কোন পেজ খুলবে তা এখানে। পেজের ভেতরের জিনিস features/ ফোল্ডারে।
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'dart:async';

import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'core/tls.dart';
import 'engine/bg_music.dart';
import 'engine/engine.dart';
import 'engine/site_link.dart';
import 'engine/hello.dart';
import 'engine/new_episodes.dart';
import 'engine/problems.dart';
import 'engine/sync.dart';
import 'ui/app.dart';
import 'features/catalog/presentation/screens/browse_screen.dart';
import 'features/catalog/presentation/screens/home_screen.dart';
import 'features/live_tv/presentation/screens/live_screen.dart';
import 'ui/logo.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'ui/post_popup.dart';
import 'ui/sleep_ui.dart';
import 'features/sync/presentation/widgets/sync_widgets.dart';
import 'ui/whats_new.dart';
import 'features/local/data/local_videos.dart';
import 'features/local/presentation/screens/local_videos_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Problems.start(); // before anything else, so a problem at the start is caught too
  installJanalaTlsOverrides();
  MediaKit.ensureInitialized();
  if (isDesktop) await windowManager.ensureInitialized(); // real full screen in the player
  await AppState.detectTv();
  Engine.tv = AppState.tv;
  Engine.lowRam = AppState.lowRam;
  // TV: always show where the remote is (some boxes start in "touch" mode and hide focus until a key is pressed)
  if (AppState.tv) FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
  if (AppState.tv && AppState.lowRam) {
    // Budget 32-bit / 1-2 GB AOSP TVs (e.g. Pentanik Mali-G31) freeze if decoded posters fill RAM
    PaintingBinding.instance.imageCache.maximumSizeBytes = 16 << 20;
    PaintingBinding.instance.imageCache.maximumSize = 60;
  } else if (AppState.tv || AppState.lowRam) {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 36 << 20; // 36 MB cap for 2 GB RAM TV boxes & projectors
    PaintingBinding.instance.imageCache.maximumSize = 120;
  } else if (isDesktop) {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 220 << 20; // Desktop PCs (8-32 GB RAM): keep ~1500 decoded posters
    PaintingBinding.instance.imageCache.maximumSize = 1500;
  } else {
    // Budget 4 GB Android phones (e.g. HyperOS/MIUI) are not flagged lowRam by Android OS,
    // so a 220 MB bitmap cache on top of libmpv triggers LMK kills ("closed on screen, memory full").
    // 80 MB / 350 posters keeps scrolling silky smooth while cutting peak RAM by ~140 MB.
    PaintingBinding.instance.imageCache.maximumSizeBytes = 80 << 20;
    PaintingBinding.instance.imageCache.maximumSize = 350;
  }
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

WidgetStateProperty<BorderSide?> _ring(Color c, {double width = 3}) =>
    WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? BorderSide(color: c, width: width) : null);

class JanalaApp extends StatefulWidget {
  const JanalaApp({super.key});
  @override
  State<JanalaApp> createState() => _JanalaAppState();
}

class _JanalaAppState extends State<JanalaApp> {
  final ready = ValueNotifier<bool>(false);
  final _problemRoutes = ProblemRoutes();
  bool splash = true;

  @override
  void initState() {
    super.initState();
    AppState.tab.addListener(() => Problems.tab(AppState.tab.value));
    Future<void>.delayed(const Duration(seconds: 25), () {
      if (mounted && splash) Problems.report('start', 'still on the first screen after 25 s', place: 'app');
    });
    // Failsafe: never stay stuck on Splash even if disk I/O or a Windows antivirus lock stalls startup
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (!ready.value) ready.value = true;
    });
    () async {
      try {
        await Engine.init().timeout(const Duration(seconds: 8), onTimeout: () => Problems.report('start', 'saved data took over 8 s to open', place: 'app'));
      } catch (_) {}
      try {
        AppState.load();
        BgMusic.load();
      } catch (_) {}
      try {
        SyncEngine.init();
      } catch (_) {}
      ready.value = true;
      try {
        Engine.start();
      } catch (_) {}
      // which website link to share (janalabd.cv, or workers.dev if the domain stops answering)
      Future<void>.delayed(const Duration(seconds: 8), () => SiteLink.refresh().catchError((_) {}));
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
        navigatorObservers: [_problemRoutes],
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          useMaterial3: true,
          fontFamily: 'Inter',
          fontFamilyFallback: const ['HindSiliguri'],
          scaffoldBackgroundColor: th.bg,
          colorScheme: ColorScheme.dark(primary: th.accent, secondary: amber, surface: th.ink900),
          // TV remote / projector / keyboard: unmistakable high-contrast white focus ring + luminous halo
          focusColor: Colors.white.withValues(alpha: 0.24),
          filledButtonTheme: FilledButtonThemeData(
            style: ButtonStyle(
              side: _ring(Colors.white, width: 3.5),
              overlayColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.28) : null),
              elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? 10 : 0),
              shadowColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.72) : Colors.transparent),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: ButtonStyle(
              side: _ring(Colors.white, width: 3),
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.20) : null),
              overlayColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.22) : null),
              elevation: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? 6 : 0),
              shadowColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.5) : Colors.transparent),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: ButtonStyle(
              side: _ring(Colors.white, width: 2.5),
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.18) : null),
            ),
          ),
          iconButtonTheme: IconButtonThemeData(
            style: ButtonStyle(
              side: _ring(Colors.white, width: 2.5),
              backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.focused) ? Colors.white.withValues(alpha: 0.24) : null),
            ),
          ),
          chipTheme: const ChipThemeData(side: BorderSide.none),
          snackBarTheme: SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFF14141E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
            ),
            contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          // sleek 6px dark theme-aware scrollbar across Windows/Phone/iOS (hidden on TV)
          scrollbarTheme: ScrollbarThemeData(
            radius: const Radius.circular(999),
            thickness: WidgetStateProperty.all(AppState.tv ? 0.0 : 6.0),
            crossAxisMargin: 2,
            mainAxisMargin: 4,
            trackColor: WidgetStateProperty.all(Colors.transparent),
            trackBorderColor: WidgetStateProperty.all(Colors.transparent),
            thumbColor: WidgetStateProperty.resolveWith((s) {
              if (AppState.tv) return Colors.transparent;
              if (s.contains(WidgetState.dragged) || s.contains(WidgetState.hovered)) {
                return th.accent.withValues(alpha: 0.78);
              }
              return Colors.white.withValues(alpha: 0.18);
            }),
          ),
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
        builder: (context, child) => Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            BgMusic.recordActivity();
            Problems.pointerDown(e);
          },
          onPointerUp: Problems.pointerUp,
          onPointerSignal: (_) => BgMusic.recordActivity(),
          child: Stack(children: [
            FocusTraversalGroup(policy: ReadingOrderTraversalPolicy(requestFocusCallback: _focusAndCenter), child: child!),
            const SleepCard(), // the sleep timer's last minute, over every page
          ]),
        ),
        shortcuts: {...WidgetsApp.defaultShortcuts, const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent()},
        home: ValueListenableBuilder<String?>(
          valueListenable: SyncEngine.deviceBanned,
          builder: (_, banned, __) {
            if (banned != null && banned.isNotEmpty) return const _DeviceBannedScreen();
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 450),
              child: splash ? Splash(key: const ValueKey('splash'), ready: ready, onDone: () => setState(() => splash = false)) : const Shell(key: ValueKey('shell')),
            );
          },
        ),
      );
      },
    );
  }
}

class _DeviceBannedScreen extends StatefulWidget {
  const _DeviceBannedScreen();
  @override
  State<_DeviceBannedScreen> createState() => _DeviceBannedScreenState();
}

class _DeviceBannedScreenState extends State<_DeviceBannedScreen> {
  static const _telegramUrl = 'https://t.me/+81JRX2cBNJFhNWM1';
  bool _checking = false;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final devId = SyncEngine.deviceId;
    return ListenableBuilder(
      listenable: AppState.lang,
      builder: (context, _) {
        final bn = AppState.lang.value == 'bn';
        return Scaffold(
          backgroundColor: const Color(0xFF07070A),
          body: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF14141C),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        height: 5,
                        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Colors.redAccent, amber, Colors.redAccent])),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.redAccent.withValues(alpha: 0.16),
                                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.45)),
                              ),
                              child: const Text('🚫', style: TextStyle(fontSize: 30)),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              bn ? 'এই ডিভাইসটি ব্লক করা হয়েছে' : 'This Device Has Been Blocked',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              bn
                                  ? 'ভুয়া পেমেন্ট তথ্য অথবা অশালীন আচরণের কারণে অ্যাডমিন এই ডিভাইসে জানালা অ্যাপ ব্যবহার করা বন্ধ করে দিয়েছেন। এটি ভুলবশত হয়ে থাকলে নিচের টেলিগ্রাম গ্রুপে আপনার ডিভাইস আইডি সহ যোগাযোগ করুন।'
                                  : 'Access to Janala has been restricted on this device by the admin due to a fake payment submission or inappropriate behavior. If you believe this was a mistake, please contact us on Telegram with your Device ID below.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13.5, height: 1.55, color: Colors.white70),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          bn ? 'আপনার ডিভাইস আইডি' : 'YOUR DEVICE ID',
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: Colors.white54),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          devId,
                                          style: const TextStyle(fontFamily: 'monospace', fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(text: devId));
                                      setState(() => _copied = true);
                                      Future.delayed(const Duration(milliseconds: 1800), () {
                                        if (mounted) setState(() => _copied = false);
                                      });
                                    },
                                    child: Text(
                                      _copied ? (bn ? 'কপি হয়েছে ✓' : 'Copied ✓') : (bn ? 'কপি' : 'Copy'),
                                      style: const TextStyle(fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFF38BDF8),
                                  backgroundColor: const Color(0xFF229ED9).withValues(alpha: 0.16),
                                  side: BorderSide(color: const Color(0xFF38BDF8).withValues(alpha: 0.45)),
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () => openUrl(_telegramUrl),
                                icon: const Icon(Icons.send_rounded, size: 16),
                                label: Text(
                                  bn ? 'টেলিগ্রাম গ্রুপে যোগাযোগ করুন' : 'Contact Support on Telegram',
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                OutlinedButton(
                                  onPressed: () => AppState.setLang(bn ? 'en' : 'bn'),
                                  child: Text(bn ? 'EN' : 'বাংলা', style: const TextStyle(fontWeight: FontWeight.w800)),
                                ),
                                const SizedBox(width: 10),
                                FilledButton(
                                  autofocus: true,
                                  style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
                                  onPressed: _checking
                                      ? null
                                      : () async {
                                          setState(() => _checking = true);
                                          await SyncEngine.checkDeviceBan();
                                          if (mounted) setState(() => _checking = false);
                                        },
                                  child: Text(_checking ? '…' : (bn ? 'আবার চেক করুন' : 'Check Again'), style: const TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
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
  static final Object _liveTabMusicHold = Object();
  final _pages = const [HomeScreen(), BrowseScreen(type: 'movie'), BrowseScreen(type: 'series'), LiveScreen(), SearchScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKeyActivity);
    Engine.scanDone.addListener(_done);
    Engine.ispChangePrompt.addListener(_onIspChangePrompt);
    Engine.outsideBdCountry.addListener(_onOutsideBd);
    SyncEngine.pairNotice.addListener(_onPairNotice);
    SyncEngine.supportDecision.addListener(_onSupportDecision);
    SyncEngine.adminNotice.addListener(_onAdminNotice);
    SyncEngine.feedbackReply.addListener(_onFeedbackReply);
    // Android "Open with Janala" from a file manager / gallery / WhatsApp: play that video
    LocalVideos.incoming.addListener(_onIncomingVideo);
    LocalVideos.checkIncoming();
    AppState.searchRequest.addListener(_onSearchRequest);
    // what's new in this update (once), then a quiet check for a newer version
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (SyncEngine.pairNotice.value != null) _onPairNotice();
        if (Engine.ispChangePrompt.value != null) _onIspChangePrompt();
        if (Engine.outsideBdCountry.value != null) _onOutsideBd();
        if (SyncEngine.supportDecision.value != null) _onSupportDecision();
        if (SyncEngine.adminNotice.value != null) _onAdminNotice();
        // the pass's last 3 days: a gentle "renew" once a day (after the start-up popups)
        Future<void>.delayed(const Duration(seconds: 8), () {
          if (mounted && SyncEngine.adminNotice.value == null) maybeAutoRenewReminder(context);
        });
        if (SyncEngine.feedbackReply.value != null) _onFeedbackReply();
        WhatsNew.run(context).then((_) async {
          if (!mounted) return;
          Posts.start(context);
          Future<void>.delayed(const Duration(seconds: 2), () {
            if (mounted) SupportPopup.maybeShow(context);
          });
        });
      }
      Hello.send(); // once a day: counted on the owner's admin page (random id + phone model)
      Hello.startPresence(); // 3-minute foreground heartbeat while statistics are on
      // Start after splash intro chime disposes (~2s) so two libmpv players never overlap in RAM
      Future<void>.delayed(const Duration(milliseconds: 2400), () {
        if (mounted) BgMusic.start();
      });
      NewEpisodes.start();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    NewEpisodes.away = state == AppLifecycleState.paused || state == AppLifecycleState.hidden;
    Hello.onLifecycle(state);
    if (state == AppLifecycleState.resumed) {
      BgMusic.setAppBackgrounded(false);
      Hello.send(); // left open since yesterday, or offline at the start
      SyncEngine.checkDeepLink();
      LocalVideos.checkIncoming();
      if (SyncEngine.paired.value) SyncEngine.pull();
    } else if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused || state == AppLifecycleState.detached) {
      BgMusic.setAppBackgrounded(true);
      if (SyncEngine.paired.value) SyncEngine.pushNow();
    }
  }

  bool _onKeyActivity(KeyEvent _) {
    BgMusic.recordActivity();
    return false;
  }

  void _onIncomingVideo() {
    final v = LocalVideos.incoming.value;
    if (v == null) return;
    LocalVideos.incoming.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) LocalVideosScreen.play(context, v);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKeyActivity);
    WidgetsBinding.instance.removeObserver(this);
    Engine.scanDone.removeListener(_done);
    Engine.ispChangePrompt.removeListener(_onIspChangePrompt);
    Engine.outsideBdCountry.removeListener(_onOutsideBd);
    SyncEngine.pairNotice.removeListener(_onPairNotice);
    SyncEngine.supportDecision.removeListener(_onSupportDecision);
    SyncEngine.adminNotice.removeListener(_onAdminNotice);
    SyncEngine.feedbackReply.removeListener(_onFeedbackReply);
    LocalVideos.incoming.removeListener(_onIncomingVideo);
    AppState.searchRequest.removeListener(_onSearchRequest);
    super.dispose();
  }

  void _onSearchRequest() {
    if (AppState.searchRequest.value != null && mounted && tab != 4) {
      setState(() => tab = 4);
    }
  }

  bool _decDialogOpen = false;
  Future<void> _onSupportDecision() async {
    final dec = SyncEngine.supportDecision.value;
    if (!mounted || dec == null || _decDialogOpen) return;
    _decDialogOpen = true;
    try {
      await showSupportDecisionDialog(context, dec.$2, amount: dec.$3, name: dec.$4);
    } finally {
      _decDialogOpen = false;
      SyncEngine.dismissSupportDecision();
    }
  }

  bool _noticeOpen = false;
  /// a note from the admin (renew reminder): once, with the live time left and a Renew button
  Future<void> _onAdminNotice() async {
    final n = SyncEngine.adminNotice.value;
    if (!mounted || n == null || _noticeOpen) return;
    _noticeOpen = true;
    try {
      final msg = AppState.lang.value == 'bn' ? (n.$3.isNotEmpty ? n.$3 : n.$4) : (n.$4.isNotEmpty ? n.$4 : n.$3);
      await showRenewReminder(context, message: msg);
    } finally {
      _noticeOpen = false;
      SyncEngine.dismissAdminNotice();
    }
  }

  bool _fbReplyDialogOpen = false;
  Future<void> _onFeedbackReply() async {
    final fr = SyncEngine.feedbackReply.value;
    if (!mounted || fr == null || _fbReplyDialogOpen) return;
    _fbReplyDialogOpen = true;
    try {
      await showFeedbackReplyDialog(context, originalMessage: fr.$2, reply: fr.$3, userName: fr.$5);
    } finally {
      _fbReplyDialogOpen = false;
      SyncEngine.dismissFeedbackReply();
    }
  }

  bool _ispDialogOpen = false;
  Future<void> _onIspChangePrompt() async {
    final ispName = Engine.ispChangePrompt.value;
    if (!mounted || ispName == null || _ispDialogOpen) return;
    _ispDialogOpen = true;
    final ispLabel = ispName.isNotEmpty ? ' ($ispName)' : '';
    final refresh = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF14141C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: amber.withValues(alpha: 0.45)),
        ),
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: amber.withValues(alpha: 0.4)),
              ),
              child: const Text('🌐', style: TextStyle(fontSize: 18)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(t('New Internet (ISP) Detected', 'নতুন ইন্টারনেট (ISP) পাওয়া গেছে'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  if (ispName.isNotEmpty)
                    Text(ispName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: amber)),
                ],
              ),
            ),
          ],
        ),
        content: Text(
          t(
            'You switched to a new internet network$ispLabel — your previous servers may not respond here. Refresh once to connect the working servers & Live TV for this ISP.',
            'আপনি নতুন ইন্টারনেটে$ispLabel যুক্ত হয়েছেন — আগের সার্ভারগুলো এই নেটওয়ার্কে নাও চলতে পারে। এই ISP-র চালু সার্ভার ও লাইভ টিভি কানেক্ট করতে একবার রিফ্রেশ করে নিন।',
          ),
          style: const TextStyle(fontSize: 13.5, height: 1.5, color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('Later', 'পরে'), style: const TextStyle(color: Colors.white60, fontWeight: FontWeight.w700)),
          ),
          FilledButton.icon(
            autofocus: true,
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(t('Refresh Now', 'এখনই রিফ্রেশ করুন'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    _ispDialogOpen = false;
    if (refresh == true) {
      unawaited(Engine.confirmIspRefresh());
    } else {
      Engine.dismissIspPrompt();
    }
  }

  bool _outsideBdOpen = false;
  Future<void> _onOutsideBd() async {
    final cc = Engine.outsideBdCountry.value;
    if (!mounted || cc == null || _outsideBdOpen) return;
    _outsideBdOpen = true;
    final openLocal = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ListenableBuilder(
        listenable: AppState.lang,
        builder: (_, __) => AlertDialog(
          backgroundColor: const Color(0xFF14141C),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: const Color(0xFF10B981).withValues(alpha: 0.45)),
          ),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.4)),
                ),
                child: const Text('🇧🇩', style: TextStyle(fontSize: 18)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(t('Connecting from Outside Bangladesh', 'বাংলাদেশের বাইরে থেকে সংযুক্ত'), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
                    Text(t('Detected region: $cc', 'শনাক্তকৃত অঞ্চল: $cc'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF34D399))),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => AppState.setLang(AppState.lang.value == 'bn' ? 'en' : 'bn'),
                child: Text(AppState.lang.value == 'bn' ? 'EN' : 'বাংলা', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(
                    "Janala's automatic BDIX/FTP movie & series servers only work on Bangladeshi ISP networks, so those FTP servers won't load from outside Bangladesh.",
                    'জানালার অটোমেটিক BDIX/FTP মুভি ও সিরিজ সার্ভারগুলো শুধু বাংলাদেশের ইন্টারনেট (ISP) নেটওয়ার্কে চলে। তাই দেশের বাইরে থেকে এই FTP সার্ভারগুলো লোড হবে না।',
                  ),
                  style: const TextStyle(fontSize: 13.5, height: 1.5, color: Colors.white70),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Text(
                    t(
                      'What you can still use outside Bangladesh:\n• 📁 My Videos — play movies & series stored on your device with subtitles.\n• 🌐 Own Server / M3U — add your own Emby, Jellyfin, FTP or IPTV playlist in Servers.',
                      'দেশের বাইরে যেভাবে জানালা ব্যবহার করবেন:\n• 📁 আমার ভিডিও — আপনার ডিভাইসে রাখা নিজের মুভি/সিরিজ ফাইল (সাবটাইটেলসহ) জানালার প্লেয়ারে দেখতে পারবেন।\n• 🌐 নিজস্ব সার্ভার / M3U — Servers থেকে আপনার নিজের Emby, Jellyfin, FTP বা IPTV লিংক যোগ করে চালাতে পারবেন।',
                    ),
                    style: const TextStyle(fontSize: 12.5, height: 1.5, color: Colors.white70),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (!AppState.tv)
              FilledButton.icon(
                autofocus: true,
                style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const Icon(Icons.video_library_rounded, size: 18),
                label: Text(t('Open My Videos', 'আমার ভিডিও খুলুন'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            TextButton(
              autofocus: AppState.tv,
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Got it', 'ঠিক আছে'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
    _outsideBdOpen = false;
    Engine.dismissOutsideBd();
    if (openLocal == true && mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LocalVideosScreen()));
    }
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
    // Live TV's small player pauses on other tabs; every tab change (here or from add-ons) passes through build
    if (AppState.tab.value != tab) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppState.tab.value = tab;
        // like Normal Janala: no theme music on the Live TV page at all
        BgMusic.hold(_liveTabMusicHold, tab == 3);
      });
    }
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current]),
      builder: (context, _) => PopScope(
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
            if (!AppState.tv && tab != 3)
              const Positioned(
                right: 14,
                bottom: 14,
                child: FloatingSupportFeedbackDock(),
              ),
          ]);
          // a wide window (PC, TV, tablet): clean left menu with live bilingual labels
          if (box.maxWidth >= 900) {
            return Scaffold(
              body: Row(children: [
                _SideRail(
                  selected: tab,
                  items: items,
                  onSelect: (i) => setState(() => tab = i),
                  onSupport: () => SupportPopup.show(context),
                  // add-ons (e.g. private test builds) can put one more item above Support here
                  extra: null,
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
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => setState(() => tab = i),
              destinations: [
                for (final (o, f, l) in items)
                  NavigationDestination(icon: Icon(o), selectedIcon: Icon(f), label: l),
              ],
            ),
          );
        }),
      ),
    );
  }
}


/// PC / TV left menu. Built by hand (instead of NavigationRail) so the remote's position is
/// unmistakable on a TV: the focused item gets a white ring + glass fill + small lift, the open
/// tab keeps its accent pill, and a mouse only gets a faint glass hover with a hand cursor.
class _SideRail extends StatelessWidget {
  const _SideRail({required this.selected, required this.items, required this.onSelect, required this.onSupport, this.extra});
  final int selected;
  final Widget? extra;
  final List<(IconData, IconData, String)> items;
  final ValueChanged<int> onSelect;
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.surface900,
        child: SizedBox(
          width: 88,
          child: Column(children: [
              Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 22),
                child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.asset('assets/icon.png', width: 44, height: 44)),
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(children: [
                    for (var i = 0; i < items.length; i++)
                      _RailItem(
                        icon: i == selected ? items[i].$2 : items[i].$1,
                        label: items[i].$3,
                        selected: i == selected,
                        onTap: () => onSelect(i),
                      ),
                    if (extra != null) Padding(padding: const EdgeInsets.only(top: 10), child: extra!),
                    Padding(
                      padding: const EdgeInsets.only(top: 10, bottom: 14),
                      child: _RailItem(
                        icon: Icons.favorite_rounded,
                        iconColor: const Color(0xFFFF4D94),
                        label: t('Support', 'সাপোর্ট'),
                        selected: false,
                        onTap: onSupport,
                      ),
                    ),
                  ]),
                ),
              ),
            ]),
        ),
      );
}

class _RailItem extends StatefulWidget {
  const _RailItem({required this.icon, required this.label, required this.selected, required this.onTap, this.iconColor});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? iconColor;
  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _focus = false, _hover = false;

  @override
  Widget build(BuildContext context) {
    final sel = widget.selected;
    final accent = AppTheme.accent;
    final on = sel || _focus || _hover;
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      shortcuts: const {SingleActivator(LogicalKeyboardKey.select): ActivateIntent()},
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap())},
      onShowFocusHighlight: (v) {
        if (mounted && v != _focus) setState(() => _focus = v);
      },
      onShowHoverHighlight: (v) {
        if (mounted && v != _hover) setState(() => _hover = v);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _focus ? 1.06 : 1.0,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            width: 76,
            margin: const EdgeInsets.symmetric(vertical: 3),
            padding: const EdgeInsets.symmetric(vertical: 7),
            decoration: BoxDecoration(
              color: _focus ? Colors.white.withValues(alpha: 0.14) : (_hover ? Colors.white.withValues(alpha: 0.07) : Colors.transparent),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _focus ? Colors.white : Colors.transparent, width: 2.5),
              boxShadow: _focus ? [BoxShadow(color: Colors.white.withValues(alpha: 0.22), blurRadius: 12)] : null,
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 130),
                width: 52,
                height: 30,
                decoration: BoxDecoration(color: sel ? accent : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                alignment: Alignment.center,
                child: Icon(widget.icon, size: sel ? 24 : 23, color: widget.iconColor ?? (on ? Colors.white : Colors.white60)),
              ),
              const SizedBox(height: 4),
              Text(
                widget.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: on ? Colors.white : Colors.white60, fontWeight: sel || _focus ? FontWeight.w800 : FontWeight.w600),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
