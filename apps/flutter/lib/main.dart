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
import 'engine/hello.dart';
import 'engine/sync.dart';
import 'ui/app.dart';
import 'features/catalog/presentation/screens/browse_screen.dart';
import 'features/catalog/presentation/screens/home_screen.dart';
import 'features/live_tv/presentation/screens/live_screen.dart';
import 'ui/logo.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'ui/post_popup.dart';
import 'features/sync/presentation/widgets/sync_widgets.dart';
import 'ui/whats_new.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installJanalaTlsOverrides();
  MediaKit.ensureInitialized();
  if (isDesktop) await windowManager.ensureInitialized(); // real full screen in the player
  await AppState.detectTv();
  Engine.tv = AppState.tv;
  Engine.lowRam = AppState.lowRam;
  if (AppState.tv || AppState.lowRam) {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 36 << 20; // 36 MB cap for 2 GB RAM TV boxes & projectors
    PaintingBinding.instance.imageCache.maximumSize = 120;
  } else {
    PaintingBinding.instance.imageCache.maximumSizeBytes = 220 << 20; // keep ~1500 decoded posters in RAM for instant up/down scroll
    PaintingBinding.instance.imageCache.maximumSize = 1500;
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
  bool splash = true;

  @override
  void initState() {
    super.initState();
    // Failsafe: never stay stuck on Splash even if disk I/O or a Windows antivirus lock stalls startup
    Future<void>.delayed(const Duration(seconds: 5), () {
      if (!ready.value) ready.value = true;
    });
    () async {
      try {
        await Engine.init().timeout(const Duration(seconds: 8), onTimeout: () {});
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
          onPointerDown: (_) => BgMusic.recordActivity(),
          onPointerSignal: (_) => BgMusic.recordActivity(),
          child: FocusTraversalGroup(policy: ReadingOrderTraversalPolicy(requestFocusCallback: _focusAndCenter), child: child!),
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
  final _pages = const [HomeScreen(), BrowseScreen(type: 'movie'), BrowseScreen(type: 'series'), LiveScreen(), SearchScreen(), SettingsScreen()];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKeyActivity);
    Engine.scanDone.addListener(_done);
    Engine.ispChangePrompt.addListener(_onIspChangePrompt);
    SyncEngine.pairNotice.addListener(_onPairNotice);
    SyncEngine.supportDecision.addListener(_onSupportDecision);
    SyncEngine.feedbackReply.addListener(_onFeedbackReply);
    // what's new in this update (once), then a quiet check for a newer version
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (SyncEngine.pairNotice.value != null) _onPairNotice();
        if (Engine.ispChangePrompt.value != null) _onIspChangePrompt();
        if (SyncEngine.supportDecision.value != null) _onSupportDecision();
        if (SyncEngine.feedbackReply.value != null) _onFeedbackReply();
        WhatsNew.run(context).then((_) {
          if (!mounted) return;
          Posts.start(context);
          Future<void>.delayed(const Duration(seconds: 2), () {
            if (mounted && !SyncEngine.safetyFlags.value.disableSupporterFlow) SupportPopup.maybeShow(context);
          });
        });
      }
      Hello.send(); // once a day: counted on the owner's admin page (random id + phone model)
      // Start after splash intro chime disposes (~2s) so two libmpv players never overlap in RAM
      Future<void>.delayed(const Duration(milliseconds: 2400), () {
        if (mounted) BgMusic.start();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      BgMusic.setAppBackgrounded(false);
      SyncEngine.checkDeepLink();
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

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKeyActivity);
    WidgetsBinding.instance.removeObserver(this);
    Engine.scanDone.removeListener(_done);
    Engine.ispChangePrompt.removeListener(_onIspChangePrompt);
    SyncEngine.pairNotice.removeListener(_onPairNotice);
    SyncEngine.supportDecision.removeListener(_onSupportDecision);
    SyncEngine.feedbackReply.removeListener(_onFeedbackReply);
    super.dispose();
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
            const _SafetyNoticeBanner(),
            ThemePreviewBanner(
              onUnlock: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
            ),
            ValueListenableBuilder<SafetyFlags>(
              valueListenable: SyncEngine.safetyFlags,
              builder: (_, sf, __) => (!AppState.tv && tab != 3 && !sf.disableSupporterFlow)
                  ? const Positioned(
                      right: 14,
                      bottom: 14,
                      child: FloatingSupportFeedbackDock(),
                    )
                  : const SizedBox.shrink(),
            ),
          ]);
          // a wide window (PC, TV, tablet): clean left menu with live bilingual labels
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
                  destinations: [
                    for (final (o, f, l) in items)
                      NavigationRailDestination(
                        icon: Icon(o),
                        selectedIcon: Icon(f),
                        label: Text(l),
                      ),
                  ],
                  trailing: Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 14),
                    child: SizedBox(
                      width: 68,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => SupportPopup.show(context),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            const Icon(Icons.favorite_rounded, color: Color(0xFFFF4D94), size: 24),
                            const SizedBox(height: 3),
                            Text(
                              t('Support', 'সাপোর্ট'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ]),
                        ),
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

class _SafetyNoticeBanner extends StatelessWidget {
  const _SafetyNoticeBanner();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SafetyNotice?>(
      valueListenable: SyncEngine.safetyNotice,
      builder: (context, notice, _) {
        if (notice == null) return const SizedBox.shrink();
        final isBn = AppState.lang.value == 'bn';
        final title = (isBn && notice.titleBn.isNotEmpty) ? notice.titleBn : notice.title;
        final body = (isBn && notice.bodyBn.isNotEmpty) ? notice.bodyBn : notice.body;
        final (bg, border, icon, icColor) = switch (notice.severity) {
          'critical' => (const Color(0xEB450A0A), const Color(0x88F87171), Icons.error_outline_rounded, const Color(0xFFFCA5A5)),
          'warn' => (const Color(0xEB451A03), const Color(0x88FBBF24), Icons.warning_amber_rounded, const Color(0xFFFCD34D)),
          _ => (const Color(0xEB082F49), const Color(0x8838BDF8), Icons.info_outline_rounded, const Color(0xFF7DD3FC)),
        };
        return Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: border),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 6))],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(icon, color: icColor, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (title.isNotEmpty)
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            if (body.isNotEmpty)
                              Padding(
                                padding: EdgeInsets.only(top: title.isNotEmpty ? 2 : 0),
                                child: Text(
                                  body,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 12, height: 1.3),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (notice.actionUrl.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => openUrl(notice.actionUrl),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white.withValues(alpha: 0.16),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            notice.actionLabel.isNotEmpty ? notice.actionLabel : t('Open', 'খুলুন'),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                        ),
                      ],
                      if (notice.dismissible) ...[
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: t('Dismiss', 'বন্ধ করুন'),
                          icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 18),
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          padding: EdgeInsets.zero,
                          onPressed: () => SyncEngine.dismissSafetyNotice(notice.id),
                        ),
                      ],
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

