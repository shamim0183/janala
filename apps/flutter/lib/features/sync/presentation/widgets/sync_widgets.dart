/// QR Device Pairing (Link Devices), Voluntary Supporter & Themes UI for Janala Next.
/// Responsive across Android Phone/Tablet, Windows PC, and Android TV (D-pad remote focus).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../engine/engine.dart';
import '../../../../engine/sync.dart';
import '../providers/sync_providers.dart';
import '../screens/qr_scanner_screen.dart';
import '../../../supporter/presentation/supporter_thank_you_dialog.dart';
import '../../../../ui/app.dart';
import 'qr_widget.dart';

class SupporterBadge extends StatelessWidget {
  const SupporterBadge({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: SyncEngine.supporter,
      builder: (_, isSup, __) {
        if (!isSup) return const SizedBox.shrink();
        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 2 : 3.5),
          decoration: BoxDecoration(
            color: amber.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: amber.withValues(alpha: 0.4)),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.auto_awesome_rounded, size: compact ? 11 : 13, color: amber),
            const SizedBox(width: 4),
            Text(
              t('Supporter', 'সাপোর্টার'),
              style: TextStyle(color: amber, fontSize: compact ? 10.5 : 11.5, fontWeight: FontWeight.w800),
            ),
          ]),
        );
      },
    );
  }
}

class SyncStatusPill extends StatelessWidget {
  const SyncStatusPill({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([SyncEngine.paired, SyncEngine.syncing, SyncEngine.devices, AppState.lang]),
      builder: (_, __) {
        final on = SyncEngine.paired.value;
        final busy = SyncEngine.syncing.value;
        final n = SyncEngine.devices.value.length;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: on ? bdGreen.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: on ? bdGreen.withValues(alpha: 0.35) : Colors.white12),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (busy)
              const SizedBox(width: 10, height: 10, child: CircularProgressIndicator(strokeWidth: 1.8, color: bdGreen))
            else
              Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: on ? bdGreen : Colors.white30)),
            const SizedBox(width: 6),
            Text(
              on
                  ? (n > 1 ? t('Synced · $n devices', 'সিংকড · ${bnNum(n)}টি ডিভাইস') : t('Sync active', 'সিংক চালু'))
                  : t('Local only', 'শুধু এই ডিভাইসে'),
              style: TextStyle(color: on ? bdGreen : Colors.white60, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ]),
        );
      },
    );
  }
}

class SupporterNudgeCard extends StatelessWidget {
  const SupporterNudgeCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!SyncEngine.shouldShowNudge()) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: LayoutBuilder(builder: (context, box) {
        // a phone held upright: shorter words, so the button and the X don't squeeze them into a tall column
        final narrow = box.maxWidth < 520;
        return Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(
            color: AppTheme.surface900,
            gradient: LinearGradient(colors: [Color.alphaBlend(amber.withValues(alpha: 0.13), AppTheme.surface900), AppTheme.surface900]),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: amber.withValues(alpha: 0.28)),
          ),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: amber.withValues(alpha: 0.16)),
              child: const Icon(Icons.favorite_rounded, color: amber, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    narrow
                        ? t('Enjoying Janala?', 'জানালা ভালো লাগছে?')
                        : t('Enjoying Janala? 100% Free & Ad-Free.', 'জানালা ভালো লাগছে? ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত।'),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 2),
                Text(
                    narrow
                        ? t('Support it, get a badge & 5 themes', 'সাপোর্ট করলে ব্যাজ ও ৫টি থিম')
                        : t('Voluntary support unlocks Supporter badge & 5 extra themes.', 'স্বেচ্ছায় সাপোর্ট করলে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।'),
                    style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.3)),
              ]),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: amber,
                foregroundColor: Colors.black,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
              child: Text(t('Support', 'সাপোর্ট'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            ),
            IconButton(
              tooltip: t('Dismiss', 'বন্ধ করুন'),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white54),
              onPressed: SyncEngine.dismissNudge,
            ),
          ]),
        );
      }),
    );
  }
}

class LinkDevicesPage extends ConsumerStatefulWidget {
  const LinkDevicesPage({super.key});
  @override
  ConsumerState<LinkDevicesPage> createState() => _LinkDevicesPageState();
}

class _LinkDevicesPageState extends ConsumerState<LinkDevicesPage> {
  final _codeCtrl = TextEditingController();
  bool _showCodeInput = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(syncControllerProvider.notifier).initRoom(autoCreate: isDesktop || AppState.tv));
      }
    });
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pairFromInput() async {
    final raw = _codeCtrl.text.trim();
    if (raw.isEmpty) return;
    final res = await ref.read(syncControllerProvider.notifier).pair(raw);
    if (!mounted) return;
    if (res.ok) {
      _codeCtrl.clear();
      setState(() => _showCodeInput = false);
    }
    toast(context, res.message, ok: res.ok);
  }

  Future<void> _generateQr() async {
    await ref.read(syncControllerProvider.notifier).generateQrAndCode();
  }

  Future<void> _scanQr(BuildContext context) async {
    if (ref.read(syncControllerProvider).busy) return;
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (!mounted || raw == null || raw.trim().isEmpty) return;
    final res = await ref.read(syncControllerProvider.notifier).pair(raw);
    if (!mounted) return;
    if (res.ok) setState(() => _showCodeInput = false);
    toast(context, res.message, ok: res.ok);
  }

  Future<void> _unlink() async {
    await ref.read(syncControllerProvider.notifier).unlink();
    if (!mounted) return;
    toast(context, t('Unlinked this device. Local watch history was kept.', 'ডিভাইস আনলিংক হয়েছে। লোকাল হিস্ট্রি নিরাপদ আছে।'));
  }

  @override
  Widget build(BuildContext context) {
    final syncState = ref.watch(syncControllerProvider);
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppState.lang,
        AppTheme.current,
      ]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        final accent = AppTheme.accent;
        final paired = syncState.paired;
        final devs = syncState.devices;
        final key = syncState.roomKey;
        final pin = syncState.pairPin;

        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(
            backgroundColor: AppTheme.surfaceBg,
            surfaceTintColor: Colors.transparent,
            title: Text(t('Link Devices', 'ডিভাইস লিংক')),
            actions: [
              if (paired)
                IconButton(
                  tooltip: t('Sync now', 'এখন সিংক করুন'),
                  icon: syncState.syncing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bdGreen))
                      : const Icon(Icons.sync_rounded),
                  onPressed: () async {
                    final ok = await ref.read(syncControllerProvider.notifier).syncNow();
                    if (context.mounted) {
                      toast(context, ok ? t('Synced just now ✓', 'এইমাত্র সিংক হয়েছে ✓') : t('Could not sync right now', 'এখন সিংক করা যায়নি'), ok: ok);
                    }
                  },
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: ListView(
                padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 16, vertical: 16),
                children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          t('Seamless Cross-Device Sync', 'সব ডিভাইসে অটোমেটিক সিংক'),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          t(
                            'No account or login needed. Scan the QR code or enter the 4-digit Pair Code to sync Continue Watching, exact playback position & Watchlist across PC, Android & TV.',
                            'কোনো অ্যাকাউন্ট বা লগইন ছাড়াই! QR স্ক্যান করুন অথবা ৪ ডিজিটের পেয়ার কোড দিন — PC, Android ফোন ও টিভিতে Continue Watching, ঠিক যেখানে থেমেছিলেন আর Watchlist সিংক থাকবে।',
                          ),
                          style: const TextStyle(color: Colors.white60, fontSize: 13.5, height: 1.45),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    const SyncStatusPill(),
                  ]),
                  const SizedBox(height: 20),

                  // Main QR + 4-digit Code + Action Card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.surface800,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: paired ? accent.withValues(alpha: 0.45) : Colors.white12),
                    ),
                    child: wide
                        ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                            if (key != null) ...[
                              _qrAndPinBlock(context, key, pin, accent, AppState.tv ? 210 : 185),
                              const SizedBox(width: 28),
                            ],
                            Expanded(child: _pairingControls(context, key, accent, paired, syncState.busy, syncState.syncing)),
                          ])
                        : Column(children: [
                            if (key != null) ...[
                              _qrAndPinBlock(context, key, pin, accent, 180),
                              const SizedBox(height: 16),
                            ],
                            _pairingControls(context, key, accent, paired, syncState.busy, syncState.syncing),
                          ]),
                  ),

                  if (paired && devs.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Text(
                      t('LINKED DEVICES (${devs.length})', 'সংযুক্ত ডিভাইস (${bnNum(devs.length)})'),
                      style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6),
                    ),
                    const SizedBox(height: 10),
                    for (final d in devs)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: AppTheme.surface800,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: d.id == SyncEngine.deviceId ? accent.withValues(alpha: 0.5) : Colors.white10),
                        ),
                        child: Row(children: [
                          Icon(_platIcon(d.plat), color: d.id == SyncEngine.deviceId ? accent : Colors.white70),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Flexible(child: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14), overflow: TextOverflow.ellipsis)),
                                if (d.id == SyncEngine.deviceId) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(color: accent.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
                                    child: Text(t('This device', 'এই ডিভাইস'), style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ]),
                              const SizedBox(height: 2),
                              Text(_ago(d.at), style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            ]),
                          ),
                          const Icon(Icons.check_circle_rounded, color: bdGreen, size: 18),
                        ]),
                      ),
                  ],

                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _qrAndPinBlock(BuildContext context, String key, String pin, Color accent, double size) {
    return Column(children: [
      QrCodeView(data: SyncEngine.qrPayloadFor(key), size: size, accent: accent),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: AppTheme.surface900,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('4-DIGIT PAIR CODE', '৪ ডিজিটের পেয়ার কোড'), style: const TextStyle(color: Colors.white54, fontSize: 10, fontWeight: FontWeight.w700)),
            const SizedBox(height: 1),
            Text(
              pin.isNotEmpty ? pin.split('').join(' ') : '• • • •',
              style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w900, fontSize: 20, letterSpacing: 2, color: Colors.white),
            ),
          ]),
          const SizedBox(width: 8),
          if (pin.isNotEmpty)
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: t('Copy 4-digit code', '৪ ডিজিট কোড কপি'),
              icon: const Icon(Icons.copy_rounded, size: 17),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: pin));
                toast(context, t('4-digit code copied: $pin ✓', '৪ ডিজিট কোড কপি হয়েছে: $pin ✓'));
              },
            ),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: t('New 4-digit code', 'নতুন ৪ ডিজিট কোড'),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            onPressed: () => ref.read(syncControllerProvider.notifier).refreshPin(),
          ),
        ]),
      ),
    ]);
  }

  Widget _pairingControls(BuildContext context, String? key, Color accent, bool paired, bool busy, bool syncing) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        key == null
            ? t('Pair with PC, Tablet or TV', 'PC, ট্যাবলেট বা TV-র সাথে লিংক করুন')
            : t('How to link another device', 'আরেকটি ডিভাইস যেভাবে যুক্ত করবেন'),
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 8),
      Text(
        t(
          '1. Tap "Scan QR Code" on your phone and scan the QR on PC/TV.\n2. Or tap "Enter 4-Digit Code" and type the 4 digits shown on your other device.',
          '১. ফোনে "QR কোড স্ক্যান" চেপে PC বা TV-র QR স্ক্যান করুন।\n২. অথবা "৪ ডিজিটের কোড দিন" চেপে অন্য ডিভাইসের ৪ ডিজিট লিখুন।',
        ),
        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
      ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (isAndroidApp && !AppState.tv)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
            onPressed: busy ? null : () => _scanQr(context),
            icon: const Icon(Icons.qr_code_scanner_rounded, size: 18),
            label: Text(t('Scan QR Code', 'QR কোড স্ক্যান')),
          ),
        if (key == null)
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: (isAndroidApp && !AppState.tv) ? AppTheme.surface900 : accent,
              foregroundColor: Colors.white,
            ),
            onPressed: _generateQr,
            icon: const Icon(Icons.qr_code_2_rounded, size: 18),
            label: Text(t('Show My QR & Code', 'আমার QR ও কোড দেখুন')),
          ),
        FilledButton.tonalIcon(
          onPressed: () => setState(() => _showCodeInput = !_showCodeInput),
          icon: const Icon(Icons.dialpad_rounded, size: 18),
          label: Text(t('Enter 4-Digit Code', '৪ ডিজিটের কোড দিন')),
        ),
        if (paired)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFF87171)),
            onPressed: _unlink,
            icon: const Icon(Icons.link_off_rounded, size: 17),
            label: Text(t('Unlink', 'আনলিংক')),
          ),
      ]),

      if (_showCodeInput) ...[
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                counterText: '',
                hintText: t('4-digit code (e.g. 4829)', '৪ ডিজিটের কোড (যেমন 4829)'),
                filled: true,
                fillColor: AppTheme.surface900,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 4),
              onSubmitted: (_) => _pairFromInput(),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
            onPressed: busy ? null : _pairFromInput,
            child: busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(t('Link', 'লিংক')),
          ),
        ]),
      ],
    ]);
  }

  static IconData _platIcon(String p) => switch (p) {
        'win' || 'pc' => Icons.laptop_windows_rounded,
        'tv' || 'lg' || 'samsung' => Icons.tv_rounded,
        'web' => Icons.language_rounded,
        _ => Icons.smartphone_rounded,
      };

  static String _ago(int ms) {
    if (ms <= 0) return t('Synced', 'সিংকড');
    final diff = DateTime.now().millisecondsSinceEpoch - ms;
    if (diff < 120000) return t('Active just now', 'এইমাত্র সক্রিয়');
    if (diff < 3600000) {
      final m = diff ~/ 60000;
      return t('Synced ${m}m ago', '${bnNum(m)} মিনিট আগে সিংকড');
    }
    if (diff < 86400000) {
      final h = diff ~/ 3600000;
      return t('Synced ${h}h ago', '${bnNum(h)} ঘণ্টা আগে সিংকড');
    }
    final d = diff ~/ 86400000;
    return t('Synced ${d}d ago', '${bnNum(d)} দিন আগে সিংকড');
  }
}

/// Compact floating banner shown across the app while a 15-second live theme preview is active.
class ThemePreviewBanner extends StatelessWidget {
  const ThemePreviewBanner({super.key, this.onUnlock});
  final VoidCallback? onUnlock;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppTheme.previewLeft, AppTheme.current, AppState.lang]),
      builder: (context, _) {
        final left = AppTheme.previewLeft.value;
        if (left <= 0) return const SizedBox.shrink();
        final th = AppTheme.spec;
        return SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Material(
                elevation: 10,
                color: th.ink900.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: th.accent.withValues(alpha: 0.75), width: 1.5),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.visibility_rounded, size: 17, color: th.accent),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        t('Previewing ${th.nameEn} · ${left}s', 'প্রিভিউ: ${th.nameBn} · ${bnNum(left)} সে'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (onUnlock != null) ...[
                      const SizedBox(width: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: th.accent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onUnlock,
                        child: Text(t('Unlock', 'আনলক'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                      ),
                    ],
                    const SizedBox(width: 6),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white70,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: AppTheme.stopPreview,
                      child: Text(t('Exit', 'বাদ দিন'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Admin-controlled Support & Feedback popup (only auto-shows when Admin turns popupEnabled ON, once per campaign version).
class SupportPopup {
  static bool _showing = false;

  static Future<void> maybeShow(BuildContext context) async {
    if (_showing) return;
    final info = await SyncEngine.fetchSupportInfo(force: true);
    if (!info.popupEnabled || !SyncEngine.shouldShowSupportPopup(info: info) || !context.mounted) return;
    SyncEngine.markSupportPopupShown(version: info.popupVersion);
    await show(context);
  }

  static Future<void> show(BuildContext context) async {
    if (_showing || !context.mounted) return;
    _showing = true;
    unawaited(SyncEngine.fetchSupportInfo(force: true));
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        builder: (_) => const _SupportPopupDialog(),
      );
    } finally {
      _showing = false;
    }
  }
}

/// Animated payment receipt for an approved Janala Duo Pass (shown once, when the app learns of the approval).
/// A ticket slides up, the tick draws itself, then the lines appear one by one.
Future<void> showDuoReceipt(BuildContext context, SupportReceipt rc) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'receipt',
      barrierColor: Colors.black.withValues(alpha: 0.82),
      transitionDuration: const Duration(milliseconds: 420),
      transitionBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.12), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
      pageBuilder: (ctx, _, __) => Center(child: _DuoReceiptCard(rc: rc)),
    );

class _DuoReceiptCard extends StatelessWidget {
  const _DuoReceiptCard({required this.rc});
  final SupportReceipt rc;

  static const _mlab = {'bkash': 'bKash', 'bank_qr': 'Bank BanglaQR', 'nagad': 'Nagad', 'bmac': 'BMAC'};

  String _date(int ms) {
    if (ms <= 0) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    const mEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const mBn = ['জানু', 'ফেব্রু', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টে', 'অক্টো', 'নভে', 'ডিসে'];
    final bn = AppState.lang.value == 'bn';
    final s = '${d.day} ${bn ? mBn[d.month - 1] : mEn[d.month - 1]} ${d.year}';
    return bn ? s.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]) : s;
  }

  @override
  Widget build(BuildContext context) {
    final until = SyncEngine.supporterUntil.value;
    final rows = <(String, String)>[
      (t('Receipt no.', 'রসিদ নং'), rc.number),
      (t('Plan', 'প্যাকেজ'), t('Janala Duo Pass · ${rc.days > 0 ? '${rc.days} days' : 'Lifetime'}', 'জানালা Duo Pass · ${rc.days > 0 ? '${rc.days} দিন' : 'লাইফটাইম'}')),
      (t('Amount', 'টাকা'), rc.amount > 0 ? '৳${rc.amount}' : '—'),
      (t('Paid with', 'পেমেন্ট'), _mlab[rc.method] ?? rc.method),
      if (rc.trxLast4.isNotEmpty) ('TrxID', '•••• ${rc.trxLast4}'),
      (t('Paid on', 'পেমেন্টের তারিখ'), _date(rc.paidAt)),
      (t('Pass valid until', 'পাস চলবে'), until == 0 ? t('Lifetime', 'লাইফটাইম') : _date(until)),
    ];
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1B1F2B), Color(0xFF141621)]),
                border: Border.all(color: amber.withValues(alpha: 0.45)),
                boxShadow: [BoxShadow(color: amber.withValues(alpha: 0.18), blurRadius: 40, spreadRadius: 2)],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(height: 5, decoration: const BoxDecoration(borderRadius: BorderRadius.vertical(top: Radius.circular(22)), gradient: LinearGradient(colors: [brand, amber, bdGreen]))),
                const SizedBox(height: 18),
                // the tick draws itself
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutBack,
                  builder: (_, v, __) => Transform.scale(
                    scale: 0.6 + 0.4 * v.clamp(0, 1.2),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: bdGreen.withValues(alpha: 0.16 * v.clamp(0, 1)), border: Border.all(color: bdGreen.withValues(alpha: v.clamp(0, 1)), width: 2.5)),
                      child: CustomPaint(painter: _TickPainter(v.clamp(0, 1).toDouble())),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(t('Payment received', 'পেমেন্ট পেয়েছি'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 3),
                Text(t('Your Duo Pass is on. Enjoy movie nights together!', 'আপনার Duo Pass চালু। একসাথে মুভি নাইট উপভোগ করুন!'),
                    textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13)),
                const SizedBox(height: 14),
                // perforation: a ticket's tear line
                Row(children: [
                  Container(width: 12, height: 24, decoration: const BoxDecoration(color: Colors.black, borderRadius: BorderRadius.horizontal(right: Radius.circular(12)))),
                  Expanded(child: LayoutBuilder(builder: (_, c) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: List.generate((c.maxWidth / 10).floor(), (_) => Container(width: 5, height: 1.5, color: Colors.white24))))),
                  Container(width: 12, height: 24, decoration: const BoxDecoration(color: Colors.black, borderRadius: BorderRadius.horizontal(left: Radius.circular(12)))),
                ]),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                  child: Column(children: [
                    for (var i = 0; i < rows.length; i++)
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: 1),
                        duration: Duration(milliseconds: 380 + i * 110),
                        curve: Curves.easeOut,
                        builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 8 * (1 - v)), child: child)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            Text(rows[i].$1, style: const TextStyle(color: Colors.white54, fontSize: 13)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(rows[i].$2,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: i == 0 || rows[i].$1 == 'TrxID' ? 'monospace' : null,
                                    color: rows[i].$1 == t('Pass valid until', 'পাস চলবে') ? bdGreen : Colors.white,
                                  )),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Row(children: [
                    const Icon(Icons.verified_rounded, color: bdGreen, size: 16),
                    const SizedBox(width: 6),
                    Expanded(child: Text(t('Verified by Janala · keep a screenshot as your receipt', 'জানালা যাচাই করেছে · রসিদ হিসেবে স্ক্রিনশট রেখে দিন'), style: const TextStyle(color: Colors.white38, fontSize: 11.5))),
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                autofocus: true,
                style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t('Great!', 'দারুণ!'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.p);
  final double p;
  @override
  void paint(Canvas c, Size s) {
    final path = Path()
      ..moveTo(s.width * 0.28, s.height * 0.52)
      ..lineTo(s.width * 0.44, s.height * 0.67)
      ..lineTo(s.width * 0.73, s.height * 0.36);
    final m = path.computeMetrics().first;
    c.drawPath(
      m.extractPath(0, m.length * p),
      Paint()
        ..color = bdGreen
        ..strokeWidth = 4.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_TickPainter o) => o.p != p;
}

/// Shown automatically once when Admin Approves (heartwarming celebration) or Rejects (dignified fake-TrxID warning).
Future<void> showSupportDecisionDialog(BuildContext context, String status, {int amount = 0, String name = ''}) async {
  final approved = status == 'approved';
  // a Duo Pass payment approved: the animated receipt instead of the "thank you for supporting" card
  final rc = SyncEngine.decisionReceipt.value;
  if (approved && rc != null && rc.duo) {
    await showDuoReceipt(context, rc);
    return;
  }
  final cleanName = name.trim();
  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => ListenableBuilder(
      listenable: AppState.lang,
      builder: (ctx, _) {
        final bn = AppState.lang.value == 'bn';
        final bnTitle = amount > 0
            ? (cleanName.isNotEmpty
                ? 'আপনার ৳$amount সাপোর্ট পেয়েছি, ধন্যবাদ $cleanName! ❤️'
                : 'আপনার ৳$amount সাপোর্ট পেয়েছি, প্রিয় সাপোর্টার! ❤️')
            : (cleanName.isNotEmpty
                ? 'আপনার সাপোর্ট ভেরিফাই হয়েছে, ধন্যবাদ $cleanName! ❤️'
                : 'আপনার সাপোর্ট ভেরিফাই হয়েছে, প্রিয় সাপোর্টার! ❤️');
        final enTitle = amount > 0
            ? (cleanName.isNotEmpty
                ? 'Received your ৳$amount support — Thank you, $cleanName! ❤️'
                : 'Received your ৳$amount support — Thank you! ❤️')
            : (cleanName.isNotEmpty
                ? 'Your Support is Verified — Thank you, $cleanName! ❤️'
                : 'Your Support is Verified, Dear Supporter! ❤️');
        return Dialog(
          backgroundColor: AppTheme.surface900,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: (approved ? bdGreen : Colors.redAccent).withValues(alpha: 0.5)),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: approved ? const [bdGreen, amber, Color(0xFFE2136E)] : const [Colors.redAccent, amber],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: (approved ? bdGreen : Colors.redAccent).withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: (approved ? bdGreen : Colors.redAccent).withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                approved
                                    ? (bn ? '🎉 ভেরিফাই সম্পন্ন' : '🎉 VERIFIED SUPPORTER')
                                    : (bn ? '⚠️ ভেরিফিকেশন বাতিল' : '⚠️ VERIFICATION FAILED'),
                                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: approved ? bdGreen : Colors.redAccent),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const PopupLangToggle(),
                                IconButton(
                                  icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                                  onPressed: () => Navigator.of(ctx).pop(),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0.72, end: 1.0),
                          duration: const Duration(milliseconds: 520),
                          curve: Curves.elasticOut,
                          builder: (_, s, child) => Transform.scale(scale: s, child: child),
                          child: Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: [
                              if (approved) ...[
                                const Positioned(left: -26, top: -4, child: Text('✨', style: TextStyle(fontSize: 16))),
                                const Positioned(right: -26, top: 2, child: Text('🎊', style: TextStyle(fontSize: 16))),
                                const Positioned(left: -18, bottom: -6, child: Text('💚', style: TextStyle(fontSize: 13))),
                                const Positioned(right: -18, bottom: -6, child: Text('✨', style: TextStyle(fontSize: 14))),
                              ],
                              Container(
                                width: 68,
                                height: 68,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: approved ? const [bdGreen, amber] : const [Color(0xFFDC2626), Color(0xFF7F1D1D)],
                                  ),
                                  boxShadow: approved
                                      ? [BoxShadow(color: bdGreen.withValues(alpha: 0.35), blurRadius: 18, spreadRadius: 2)]
                                      : null,
                                ),
                                child: Text(approved ? '🎉' : '😔', style: const TextStyle(fontSize: 32)),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          approved
                              ? (bn ? bnTitle : enTitle)
                              : (bn ? 'দুঃখিত, এই TrxID-টি সঠিক নয়' : 'Sorry, This TrxID Could Not Be Verified'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 17.5, fontWeight: FontWeight.w900),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          approved
                              ? (bn
                                  ? 'সত্যিকারের ভালো মানুষরাই অন্যের পরিশ্রমের মূল্য দিতে জানেন। আপনার আন্তরিক সাপোর্ট আমাদের মন ভরিয়ে দিয়েছে — জানালাকে সবার জন্য ১০০% ফ্রি, দ্রুত ও বিজ্ঞাপনমুক্ত রাখতে আপনিই আমাদের সবচেয়ে বড় শক্তি!'
                                  : 'Truly kind people know how to value hard work. Your heartfelt support means the world to us — you are the reason Janala stays 100% free, fast & ad-free for everyone!')
                              : (bn
                                  ? 'আমরা bKash-এ যাচাই করে দেখেছি — এই TrxID-তে কোনো পেমেন্ট আসেনি। জানালা সবার জন্য ১০০% ফ্রি এবং সাপোর্ট করা সম্পূর্ণ ঐচ্ছিক; টাকা না পাঠিয়ে ভুয়া তথ্য দেওয়াটা সত্যিই দুঃখজনক ও অনুচিত। অনুগ্রহ করে ভবিষ্যতে এমনটা করবেন না — আর সত্যিই ভুল হয়ে থাকলে সঠিক TrxID দিন।'
                                  : "We checked bKash and found no payment matching this TrxID. Janala is 100% free for everyone and supporting is completely voluntary — submitting a fake TrxID without paying is truly disappointing. Please don't do this again; if it was a genuine mistake, feel free to submit the real TrxID."),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 13, height: 1.55, color: Colors.white70),
                        ),
                        if (approved) ...[
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: bdGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: bdGreen.withValues(alpha: 0.4)),
                            ),
                            child: Row(
                              children: [
                                const Text('🎁', style: TextStyle(fontSize: 18)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    bn
                                        ? 'আনলক হয়ে গেছে: আপনার সব লিংকড ডিভাইসে ✨ Supporter ব্যাজ ও ৫টি প্রিমিয়াম থিম এখন চালু!'
                                        : 'Unlocked now: Your ✨ Supporter badge & all 5 premium themes are now active across all linked devices!',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFA7F3D0)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            if (approved) ...[
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
                                  onPressed: () {
                                    Navigator.of(ctx).pop();
                                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage()));
                                  },
                                  child: Text(bn ? '🎨 প্রিমিয়াম থিম দেখুন' : '🎨 Explore Themes', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: OutlinedButton(
                                autofocus: true,
                                onPressed: () => Navigator.of(ctx).pop(),
                                child: Text(
                                  approved ? (bn ? 'ধন্যবাদ! ❤️' : 'Thank You! ❤️') : (bn ? 'বুঝতে পেরেছি' : 'I Understand'),
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                                ),
                              ),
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
        );
      },
    ),
  );
}

/// longer feedback is cut off by the server, which counts UTF-16 units (Flutter's own maxLength counts whole letters,
/// and one Bangla letter can be several units)
const _feedbackMax = 500;

class CodeUnitLimit extends TextInputFormatter {
  CodeUnitLimit(this.max);
  final int max;
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length <= max) return newValue;
    if (oldValue.text.length >= max) return oldValue;
    final cut = StringBuffer(); // a long paste: as many whole letters as fit
    for (final c in newValue.text.characters) {
      if (cut.length + c.length > max) break;
      cut.write(c);
    }
    return TextEditingValue(text: '$cut', selection: TextSelection.collapsed(offset: cut.length));
  }
}

class _QuickFeedbackBox extends StatefulWidget {
  const _QuickFeedbackBox();
  @override
  State<_QuickFeedbackBox> createState() => _QuickFeedbackBoxState();
}

class _QuickFeedbackBoxState extends State<_QuickFeedbackBox> {
  String _mood = 'love';
  late final TextEditingController _nameCtrl = TextEditingController(text: SyncEngine.savedUserName);
  final _ctrl = TextEditingController();
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    final (ok, msg) = await SyncEngine.submitUserFeedback(
      mood: _mood,
      message: _ctrl.text,
      name: _nameCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _sent = true;
        _ctrl.clear();
      }
    });
    toast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    final bn = AppState.lang.value == 'bn';
    if (_sent) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: bdGreen.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: bdGreen.withValues(alpha: 0.4)),
        ),
        child: Text(
          bn ? '✓ আপনার মূল্যবান মতামত পৌঁছে গেছে, ধন্যবাদ! ❤️' : '✓ Your feedback has been sent, thank you! ❤️',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFFA7F3D0)),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bn ? '💬 জানালা কেমন লাগছে? নতুন কোনো ফিচার চান?' : '💬 How is Janala? Any feature ideas?',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: amber),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final (id, en, b) in [('love', '😍 Love it', '😍 দারুণ'), ('good', '👍 Good', '👍 ভালো'), ('idea', '💡 Idea', '💡 আইডিয়া')])
                ChoiceChip(
                  label: Text(bn ? b : en, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _mood == id ? Colors.black : Colors.white70)),
                  selected: _mood == id,
                  selectedColor: amber,
                  backgroundColor: Colors.white10,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _mood = id),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _nameCtrl,
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 12.5),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.person_outline_rounded, size: 16, color: amber),
              prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              hintText: bn ? 'আপনার নাম * (বাধ্যতামূলক)' : 'Your name * (required)',
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              filled: true,
              fillColor: AppTheme.surface800,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _ctrl,
            keyboardType: TextInputType.multiline,
            minLines: 6,
            maxLines: 12,
            inputFormatters: [CodeUnitLimit(_feedbackMax)],
            style: const TextStyle(fontSize: 15, height: 1.45),
            decoration: InputDecoration(
              hintText: bn ? 'মতামত বা নতুন ফিচার লিখুন…' : 'Write feedback or feature request…',
              contentPadding: const EdgeInsets.all(12),
              filled: true,
              fillColor: AppTheme.surface800,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Colors.white12)),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: ValueListenableBuilder(
              valueListenable: _ctrl,
              builder: (_, v, __) => Text('${v.text.length} / $_feedbackMax', style: const TextStyle(fontSize: 11, color: Colors.white54)),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonal(
              onPressed: _busy ? null : _send,
              child: Text(_busy ? '…' : (bn ? 'পাঠান' : 'Send'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Calm, relaxing bottom-to-top staggered entrance for popup elements (instant on low-RAM TVs).
class _StaggerReveal extends StatefulWidget {
  final int index;
  final Widget child;
  const _StaggerReveal({required this.index, required this.child});

  @override
  State<_StaggerReveal> createState() => _StaggerRevealState();
}

class _StaggerRevealState extends State<_StaggerReveal> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;
  Animation<double>? _anim;

  @override
  void initState() {
    super.initState();
    if (AppState.tv) return;
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
    _anim = CurvedAnimation(parent: _ctrl!, curve: Curves.easeOutCubic);
    final delay = Duration(milliseconds: 55 + widget.index * 65);
    Future.delayed(delay, () {
      if (mounted) _ctrl?.forward();
    });
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = _anim;
    if (anim == null) return widget.child;
    return AnimatedBuilder(
      animation: anim,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: anim.value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - anim.value)),
          child: child,
        ),
      ),
    );
  }
}

class _SupportPopupDialog extends StatefulWidget {
  const _SupportPopupDialog();
  @override
  State<_SupportPopupDialog> createState() => _SupportPopupDialogState();
}

class _SupportPopupDialogState extends State<_SupportPopupDialog> {
  bool _showSubmit = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current, SyncEngine.supportInfo, SyncEngine.pendingRequest, SyncEngine.supporter]),
      builder: (context, _) {
        final info = SyncEngine.supportInfo.value;
        final accent = AppTheme.accent;
        final pending = SyncEngine.pendingRequest.value;
        final bn = AppState.lang.value == 'bn';
        final customTitle = bn ? (info?.popupTitleBn ?? '') : (info?.popupTitleEn ?? '');
        final customBody = bn ? (info?.popupBodyBn ?? '') : (info?.popupBodyEn ?? '');
        return Dialog(
          backgroundColor: AppTheme.surface900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: amber.withValues(alpha: 0.35))),
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(context).height * 0.88),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const _AnimatedGradientRibbon(height: 9),
                Flexible(
                  child: SingleChildScrollView(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _StaggerReveal(
                        index: 0,
                        child: Row(children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                            child: const Icon(Icons.favorite_rounded, color: amber, size: 22),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(
                                customTitle.isNotEmpty ? customTitle : t('Keep Janala 100% Free & Ad-Free', 'জানালা ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখুন'),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5),
                              ),
                              Text(t('Voluntary support · unlocks 5 extra themes & Supporter badge', 'স্বেচ্ছায় সাপোর্ট · ৫টি প্রিমিয়াম থিম ও Supporter ব্যাজ আনলক'),
                                  style: const TextStyle(color: Colors.white54, fontSize: 12)),
                            ]),
                          ),
                          const PopupLangToggle(),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ]),
                      ),
                      if (customBody.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _StaggerReveal(
                          index: 1,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: amber.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: amber.withValues(alpha: 0.25)),
                            ),
                            child: Text(customBody, style: const TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFFFEF3C7))),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      _StaggerReveal(index: 2, child: _supportPitchText()),
                      if (!AppState.tv) ...[
                        const SizedBox(height: 12),
                        const _StaggerReveal(index: 3, child: _QuickFeedbackBox()),
                      ],
                      const SizedBox(height: 14),
                      if (info != null && (info.hasBankQr || info.hasQr || info.bkash.isNotEmpty)) ...[
                        _StaggerReveal(
                          index: 4,
                          child: _DualSupportQrCard(
                            hasBankQr: info.hasBankQr,
                            hasBkashQr: info.hasQr,
                            bkashNumber: info.bkash,
                            compact: true,
                            qrSize: AppState.tv ? 195 : 175,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 6),
                      _StaggerReveal(
                        index: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (pending || _showSubmit)
                              _SupportSubmitCard(compact: true, onSubmitted: () => setState(() => _showSubmit = false))
                            else
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
                                  onPressed: () => setState(() => _showSubmit = true),
                                  icon: const Icon(Icons.verified_rounded, size: 18),
                                  label: Text(t('I Supported — Submit TrxID to Verify', 'সাপোর্ট করেছি — TrxID দিয়ে ভেরিফাই করুন'), style: const TextStyle(fontWeight: FontWeight.w800)),
                                ),
                              ),
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage()));
                                  },
                                  icon: const Icon(Icons.palette_outlined, size: 16),
                                  label: Text(t('Preview Themes', 'থিম প্রিভিউ দেখুন'), style: const TextStyle(fontSize: 12.5)),
                                ),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () => Navigator.of(context).pop(),
                                child: Text(t('Later', 'পরে'), style: const TextStyle(color: Colors.white60)),
                              ),
                            ]),
                          ],
                        ),
                      ),
                    ]),
                  ),
                ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// Reusable compact EN | বাংলা language toggle pill for popups & dialogs (D-pad focusable on TV).
class PopupLangToggle extends StatelessWidget {
  const PopupLangToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (_, lang, __) {
        final bn = lang == 'bn';
        return InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: () => AppState.setLang(bn ? 'en' : 'bn'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: Colors.white24),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('EN', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: bn ? Colors.white38 : amber)),
              const Text(' | ', style: TextStyle(fontSize: 10, color: Colors.white24)),
              Text('বাংলা', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: bn ? amber : Colors.white38)),
            ]),
          ),
        );
      },
    );
  }
}

/// Color-highlighted bilingual support pitch (gentle ৳50 anchoring + highlighted perks).
Widget _supportPitchText() {
  final bn = AppState.lang.value == 'bn';
  const base = TextStyle(color: Colors.white70, fontSize: 12.6, height: 1.5);
  const greenBold = TextStyle(color: Color(0xFF6EE7B7), fontWeight: FontWeight.w800);
  const pinkBold = TextStyle(color: Color(0xFFF9A8D4), fontWeight: FontWeight.w800);
  const goldBold = TextStyle(color: amber, fontWeight: FontWeight.w800);
  return RichText(
    text: TextSpan(
      style: base,
      children: bn
          ? const [
              TextSpan(text: 'জানালা '),
              TextSpan(text: '১০০% ফ্রি ও বিজ্ঞাপনমুক্ত', style: greenBold),
              TextSpan(text: '। সার্ভার ও মেইনটেন্যান্স খরচ চালাতে আপনি যেকোনো পরিমাণ ('),
              TextSpan(text: 'যেমন: ৳৫০ বা তার বেশি', style: pinkBold),
              TextSpan(text: ') সাপোর্ট করতে পারেন ❤️ — ভেরিফাই হলেই আপনার সব ডিভাইসে '),
              TextSpan(text: '৫টি প্রিমিয়াম থিম', style: goldBold),
              TextSpan(text: ' ও '),
              TextSpan(text: '✨ Supporter ব্যাজ', style: goldBold),
              TextSpan(text: ' আনলক হয়ে যাবে।'),
            ]
          : const [
              TextSpan(text: 'Janala is '),
              TextSpan(text: '100% free & ad-free', style: greenBold),
              TextSpan(text: '. To help cover server & maintenance costs, you can support with any amount ('),
              TextSpan(text: 'e.g. ৳50 or more', style: pinkBold),
              TextSpan(text: ') ❤️ — once verified, '),
              TextSpan(text: '5 premium themes', style: goldBold),
              TextSpan(text: ' & your '),
              TextSpan(text: '✨ Supporter badge', style: goldBold),
              TextSpan(text: ' unlock automatically across all linked devices.'),
            ],
    ),
  );
}

/// "Your Duo Pass ends in 2 days 5 hours" with a live clock and a Renew button. Shown when the admin sends a
/// reminder, and by the app itself once a day during the pass's last 3 days. [message] may hold {name}/{days}.
Future<void> showRenewReminder(BuildContext context, {String? message, int price = 49}) => showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'renew',
      barrierColor: Colors.black.withValues(alpha: 0.8),
      transitionDuration: const Duration(milliseconds: 380),
      transitionBuilder: (_, a, __, child) => FadeTransition(
        opacity: a,
        child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: child),
      ),
      pageBuilder: (ctx, _, __) => Center(child: _RenewCard(message: message, price: price)),
    );

class _RenewCard extends StatefulWidget {
  const _RenewCard({this.message, required this.price});
  final String? message;
  final int price;
  @override
  State<_RenewCard> createState() => _RenewCardState();
}

class _RenewCardState extends State<_RenewCard> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static String _bnNum(String s) => s.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

  /// "2 days 5 h" / "২ দিন ৫ ঘণ্টা"
  static String left(int ms) {
    final bn = AppState.lang.value == 'bn';
    if (ms <= 0) return bn ? 'আজই শেষ' : 'ends today';
    final d = ms ~/ 86400000, h = (ms % 86400000) ~/ 3600000;
    final s = d > 0 ? (bn ? '$d দিন${h > 0 ? ' $h ঘণ্টা' : ''}' : '$d day${d == 1 ? '' : 's'}${h > 0 ? ' $h h' : ''}') : (bn ? '${h < 1 ? 1 : h} ঘণ্টা' : '${h < 1 ? 1 : h} h');
    return bn ? _bnNum(s) : s;
  }

  @override
  Widget build(BuildContext context) {
    final until = SyncEngine.supporterUntil.value;
    final ms = until - DateTime.now().millisecondsSinceEpoch;
    final d = Duration(milliseconds: ms < 0 ? 0 : ms);
    final clock = '${d.inDays}d ${(d.inHours % 24).toString().padLeft(2, '0')}:${(d.inMinutes % 60).toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    final name = SyncEngine.supporterName.value.trim();
    var msg = (widget.message ?? '').trim();
    if (msg.isEmpty) {
      msg = t('{name}, your Janala Duo Pass ends in {days}. Renew in one tap and keep the movie nights going ❤️',
          '{name}, আপনার জানালা Duo Pass-এর মেয়াদ আর {days} বাকি। এক ট্যাপে রিনিউ করে বন্ধুদের সাথে মুভি নাইট চালিয়ে যান ❤️');
    }
    msg = msg.replaceAll('{name}', name.isEmpty ? t('Hi', 'প্রিয় বন্ধু') : name).replaceAll('{days}', left(ms)).replaceAll(RegExp(r'^,\s*'), '');
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Container(
          margin: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF151824),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: amber.withValues(alpha: 0.4)),
            boxShadow: [BoxShadow(color: amber.withValues(alpha: 0.15), blurRadius: 40)],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(height: 5, decoration: const BoxDecoration(gradient: LinearGradient(colors: [brand, amber, bdGreen]))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
              child: Column(children: [
                const Text('🎬', style: TextStyle(fontSize: 30)),
                const SizedBox(height: 4),
                Text(t('Janala Duo Pass', 'জানালা Duo Pass'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 8),
                Text(ms > 0 ? t('${left(ms)} left', 'আর ${left(ms)}') : t('Your pass has ended', 'আপনার পাসের মেয়াদ শেষ'),
                    style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: amber)),
                if (ms > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(clock, style: const TextStyle(fontFamily: 'monospace', color: Colors.white54, fontSize: 13, letterSpacing: 1)),
                  ),
                const SizedBox(height: 10),
                Text(msg, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.45)),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    autofocus: true,
                    style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(50), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DuoPassPage(price: widget.price)));
                    },
                    child: Text(t('Renew Duo Pass · ৳${widget.price}', 'Duo Pass রিনিউ করুন · ৳${widget.price}'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size.fromHeight(44), foregroundColor: Colors.white60),
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(t('Later', 'পরে')),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The app's own reminder: once a day during the pass's last 3 days (not Lifetime, not a 24 h trial pass)
Future<void> maybeAutoRenewReminder(BuildContext context, {int price = 49}) async {
  if (!SyncEngine.isSupporterActive) return;
  final until = SyncEngine.supporterUntil.value;
  if (until == 0) return;
  final left = until - DateTime.now().millisecondsSinceEpoch;
  if (left <= 0 || left > 3 * 86400000 || left < 0) return;
  // the first 24 h after a payment is the waiting-for-verification pass: no "renew" while that is pending
  if (SyncEngine.pendingRequest.value) return;
  final today = DateTime.now().toIso8601String().substring(0, 10);
  if (Engine.prefs.getString('renew-reminded') == today) return;
  await Engine.prefs.setString('renew-reminded', today);
  if (context.mounted) await showRenewReminder(context, price: price);
}

/// Reusable in-app TrxID / last-4 submission card (auto-links device room so Admin 1-click approve unlocks everywhere).
class _SupportSubmitCard extends StatefulWidget {
  const _SupportSubmitCard({this.compact = false, this.onSubmitted, this.duoPrice});
  final bool compact;
  final VoidCallback? onSubmitted;

  /// Janala Duo Pass checkout: the amount is fixed (৳[duoPrice]), Duo wording, no wall name, no theme popup
  final int? duoPrice;
  bool get duo => duoPrice != null;

  @override
  State<_SupportSubmitCard> createState() => _SupportSubmitCardState();
}

class _SupportSubmitCardState extends State<_SupportSubmitCard> {
  late String _method = (SyncEngine.supportInfo.value?.hasBankQr ?? false) ? 'bank_qr' : 'bkash';
  final _trxCtrl = TextEditingController();
  late final _amtCtrl = TextEditingController(text: widget.duo ? '${widget.duoPrice}' : '');
  final _nameCtrl = TextEditingController();
  bool _sending = false;
  bool _checking = false;
  bool _forceForm = false;
  final _codeCtrl = TextEditingController();
  bool _showCode = false;
  bool _redeeming = false;
  String _proofImg = '';
  Uint8List? _proofPreview;
  bool _pickingProof = false;

  @override
  void dispose() {
    _trxCtrl.dispose();
    _amtCtrl.dispose();
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<Uint8List> _shrinkImage(Uint8List raw, int targetW) async {
    final codec = await ui.instantiateImageCodec(raw, targetWidth: targetW);
    final frame = await codec.getNextFrame();
    final bd = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    return bd != null ? bd.buffer.asUint8List() : raw;
  }

  Future<void> _pickProof() async {
    if (_pickingProof) return;
    setState(() => _pickingProof = true);
    try {
      final f = await FilePicker.pickFile(type: FileType.image);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.isEmpty) {
        if (mounted) toast(context, t('Could not read image', 'ছবি পড়া যায়নি'));
        return;
      }
      final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
      var mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
      var outBytes = bytes;
      if (outBytes.length > 200000) {
        outBytes = await _shrinkImage(bytes, 720);
        mime = 'image/png';
        if (outBytes.length > 240000) {
          outBytes = await _shrinkImage(bytes, 480);
        }
      }
      if (!mounted) return;
      setState(() {
        _proofImg = 'data:$mime;base64,${base64Encode(outBytes)}';
        _proofPreview = outBytes;
      });
    } catch (_) {
      if (mounted) toast(context, t('Could not attach screenshot', 'স্ক্রিনশট অ্যাটাচ করা যায়নি'));
    } finally {
      if (mounted) setState(() => _pickingProof = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final (ok, msg) = await SyncEngine.submitSupportRequest(
      method: _method,
      trxId: _trxCtrl.text,
      amount: _amtCtrl.text,
      wallName: _nameCtrl.text,
      proofImg: _proofImg,
      purpose: widget.duo ? 'duo' : 'support',
    );
    if (!mounted) return;
    setState(() => _sending = false);
    toast(context, msg);
    if (ok) {
      _trxCtrl.clear();
      if (!widget.duo) _amtCtrl.clear();
      _proofImg = '';
      _proofPreview = null;
      _forceForm = false;
      widget.onSubmitted?.call();
      if (mounted && !widget.duo) {
        unawaited(SupporterThankYou.show(context));
      }
    }
  }

  Future<void> _redeem() async {
    setState(() => _redeeming = true);
    final (ok, msg) = await SyncEngine.redeemSupporterCode(_codeCtrl.text, wallName: _nameCtrl.text);
    if (!mounted) return;
    setState(() => _redeeming = false);
    toast(context, msg);
    if (ok) {
      _codeCtrl.clear();
      setState(() => _showCode = false);
      widget.onSubmitted?.call();
      if (mounted) unawaited(SupporterThankYou.show(context));
    }
  }

  Future<void> _checkStatus() async {
    setState(() => _checking = true);
    await SyncEngine.pull(force: true);
    if (!mounted) return;
    setState(() => _checking = false);
    if (SyncEngine.isSupporterActive && widget.duo) {
      toast(context, t('Your Duo Pass is on ✨', 'আপনার Duo Pass চালু আছে ✨'));
    } else if (SyncEngine.isSupporterActive) {
      toast(context, t('Verified! Supporter badge & 5 themes are now active ✨', 'ভেরিফাইড! Supporter ব্যাজ ও ৫টি থিম আনলক হয়েছে ✨'));
    } else {
      toast(context, t('Still pending verification — usually approved shortly.', 'এখনো ভেরিফিকেশন অপেক্ষায় — শীঘ্রই অ্যাপ্রুভ হয়ে যাবে।'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([SyncEngine.pendingRequest, SyncEngine.supporter, AppTheme.current, AppState.lang]),
      builder: (context, _) {
        final pending = SyncEngine.pendingRequest.value;
        final accent = AppTheme.accent;

        if (pending && !_forceForm) {
          return Container(
            padding: EdgeInsets.all(widget.compact ? 12 : 16),
            decoration: BoxDecoration(
              color: bdGreen.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: bdGreen.withValues(alpha: 0.35)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.hourglass_top_rounded, color: bdGreen, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(t('Verification pending ✓', 'ভেরিফিকেশন অপেক্ষায় আছে ✓'), style: const TextStyle(color: bdGreen, fontWeight: FontWeight.w800, fontSize: 14)),
                ),
              ]),
              const SizedBox(height: 6),
              Text(
                widget.duo
                    ? t(
                        'We got your payment details. We check them (usually within a few hours); then your Duo Pass runs for a full month on all your linked devices.',
                        'আপনার পেমেন্টের তথ্য পৌঁছে গেছে। আমরা যাচাই করছি (সাধারণত কয়েক ঘণ্টার মধ্যে)। তারপর আপনার সব লিংক করা ডিভাইসে পুরো এক মাস Duo Pass চলবে।',
                      )
                    : t(
                  'Your TrxID was received! Once approved, this popup stays hidden for 30 days & all 5 themes unlock automatically across your linked devices.',
                  'আপনার TrxID পৌঁছে গেছে! অ্যাপ্রুভ হলেই ৩০ দিন কোনো পপআপ আসবে না, আর সব লিংকড ডিভাইসে ৫টি থিম অটো আনলক হবে।',
                ),
                style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.45),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                FilledButton.tonalIcon(
                  onPressed: _checking ? null : _checkStatus,
                  icon: _checking
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh_rounded, size: 16),
                  label: Text(t('Check status', 'স্ট্যাটাস চেক করুন'), style: const TextStyle(fontSize: 12.5)),
                ),
                TextButton(
                  onPressed: () => setState(() => _forceForm = true),
                  child: Text(t('Submit another', 'আরেকটি দিন'), style: const TextStyle(fontSize: 12, color: Colors.white60)),
                ),
              ]),
            ]),
          );
        }

        return Container(
          padding: EdgeInsets.all(widget.compact ? 12 : 16),
          decoration: BoxDecoration(
            color: AppTheme.surface800,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.32)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.duo ? t('How did you pay? Send us the proof', 'কীভাবে পাঠালেন? প্রমাণটা দিন') : t('Verify Your Support (Auto-Unlock)', 'সাপোর্ট ভেরিফাই করুন (অটো-আনলক)'),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: widget.compact ? 14 : 15)),
            const SizedBox(height: 4),
            Text(
              widget.duo
                  ? t(
                      'Pick how you paid, then type the TrxID / bank reference from the payment SMS or app — or just attach a screenshot of the payment.',
                      'কীভাবে টাকা পাঠিয়েছেন সেটা বাছুন। তারপর পেমেন্টের SMS বা অ্যাপ থেকে TrxID / ব্যাংক রেফারেন্স লিখুন, অথবা শুধু পেমেন্টের স্ক্রিনশট দিন।',
                    )
                  : t(
                'Enter your Bank Ref / bKash TrxID or attach a payment screenshot — all 5 themes unlock automatically once verified.',
                'ব্যাংক রেফারেন্স / bKash TrxID দিন অথবা পেমেন্ট স্ক্রিনশট অ্যাটাচ করুন — ভেরিফাই হলেই ৫টি প্রিমিয়াম থিম অটো আনলক হবে।',
              ),
              style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 10),
            if (SyncEngine.supportInfo.value?.hasBankQr ?? false) ...[
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _method = 'bank_qr'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _method == 'bank_qr' ? bdGreen.withValues(alpha: 0.22) : AppTheme.surface900,
                      foregroundColor: _method == 'bank_qr' ? bdGreen : Colors.white70,
                      side: BorderSide(color: _method == 'bank_qr' ? bdGreen : Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(t('🏦 Bank BanglaQR', '🏦 ব্যাংক বাংলাQR'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _method = 'bkash'),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: _method == 'bkash' ? const Color(0xFFE2136E).withValues(alpha: 0.22) : AppTheme.surface900,
                      foregroundColor: _method == 'bkash' ? const Color(0xFFFF6BA8) : Colors.white70,
                      side: BorderSide(color: _method == 'bkash' ? const Color(0xFFE2136E) : Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(t('📱 bKash', '📱 বিকাশ'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _trxCtrl,
              maxLength: _method == 'bank_qr' ? 32 : 10,
              textCapitalization: TextCapitalization.characters,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(_method == 'bank_qr' ? r'[a-zA-Z0-9_-]' : r'[a-zA-Z0-9]'))],
              decoration: InputDecoration(
                counterText: '',
                hintText: _method == 'bank_qr'
                    ? t('Bank Ref / TrxID (optional if screenshot)', 'ব্যাংক রেফারেন্স / TrxID (স্ক্রিনশট দিলে ঐচ্ছিক)')
                    : t('10-char bKash TrxID (e.g. DLA0MAK256)', '১০ অক্ষরের bKash TrxID (যেমন: DLA0MAK256)'),
                filled: true,
                fillColor: AppTheme.surface900,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5, letterSpacing: 1.1),
            ),
            if (!AppState.tv) ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickingProof ? null : _pickProof,
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.06),
                      foregroundColor: Colors.white.withValues(alpha: 0.88),
                      side: const BorderSide(color: Colors.white24),
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                    icon: _pickingProof
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.photo_camera_outlined, size: 17),
                    label: Text(
                      _proofImg.isNotEmpty
                          ? t('Change screenshot', 'স্ক্রিনশট পরিবর্তন করুন')
                          : t('Or attach payment screenshot (optional)', 'অথবা পেমেন্ট স্ক্রিনশট দিন (ঐচ্ছিক)'),
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (_proofPreview != null) ...[
                  const SizedBox(width: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(_proofPreview!, width: 38, height: 38, fit: BoxFit.cover),
                  ),
                  IconButton(
                    tooltip: t('Remove screenshot', 'স্ক্রিনশট সরান'),
                    onPressed: () => setState(() {
                      _proofImg = '';
                      _proofPreview = null;
                    }),
                    icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white70),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                  ),
                ],
              ]),
            ],
            const SizedBox(height: 8),
            if (!widget.duo) Row(children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: t('Amount ৳ (e.g. 50 / 100)', 'টাকা ৳ (যেমন: ৫০ / ১০০)'),
                    filled: true,
                    fillColor: AppTheme.surface900,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    hintText: t('Wall name (optional)', 'সাপোর্টার নাম (ঐচ্ছিক)'),
                    filled: true,
                    fillColor: AppTheme.surface900,
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_circle_outline_rounded, size: 18),
                label: Text(widget.duo ? t('Activate Duo Pass', 'Duo Pass চালু করুন') : t('Submit for Verification', 'ভেরিফিকেশনের জন্য পাঠান'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            Center(
              child: TextButton(
                onPressed: () => setState(() => _showCode = !_showCode),
                child: Text(
                  t('Have a supporter code? (SUP-...)', 'গিফট / সাপোর্টার কোড আছে? (SUP-...)'),
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70),
                ),
              ),
            ),
            if (_showCode) ...[
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'SUP-XXXX-XXXX',
                      isDense: true,
                      filled: true,
                      fillColor: Colors.black26,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _redeeming ? null : _redeem,
                  child: _redeeming
                      ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(t('Redeem', 'চালু করুন'), style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ]),
            ],
          ]),
        );
      },
    );
  }
}

/// Miniature Janala UI preview card showing each theme's real background, poster strip, progress bar, accent pill, and 15s Try Preview.
class _ThemeMiniCard extends StatelessWidget {
  const _ThemeMiniCard({
    required this.spec,
    required this.active,
    required this.locked,
    required this.previewSec,
    required this.onTap,
  });

  final JanalaThemeSpec spec;
  final bool active, locked;
  final int previewSec;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isPreviewingThis = active && previewSec > 0;
    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppTheme.surface800,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: active ? spec.accent : Colors.white12,
            width: active ? 2 : 1,
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Mini Janala UI mockup using this theme's real colors
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: spec.bg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: spec.ink700),
              ),
              padding: const EdgeInsets.all(7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // Mini top bar
                Row(children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: spec.accent)),
                  const SizedBox(width: 5),
                  Container(width: 28, height: 4, decoration: BoxDecoration(color: Colors.white54, borderRadius: BorderRadius.circular(2))),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(color: spec.accent, borderRadius: BorderRadius.circular(4)),
                    child: const Text('PLAY', style: TextStyle(fontSize: 6.5, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 0.4)),
                  ),
                ]),
                const SizedBox(height: 7),
                // Mini 3-poster row with Continue Watching progress bar in theme accent
                Expanded(
                  child: Row(children: [
                    for (var idx = 0; idx < 3; idx++) ...[
                      if (idx > 0) const SizedBox(width: 5),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: idx == 0 ? spec.ink800 : spec.ink900,
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: idx == 0 ? spec.accent.withValues(alpha: 0.45) : spec.ink700),
                          ),
                          child: Column(children: [
                            Expanded(
                              child: Center(
                                child: Icon(
                                  idx == 0 ? Icons.play_arrow_rounded : Icons.movie_outlined,
                                  size: idx == 0 ? 13 : 10,
                                  color: idx == 0 ? spec.accent : Colors.white24,
                                ),
                              ),
                            ),
                            if (idx == 0)
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
                                child: LinearProgressIndicator(value: 0.65, minHeight: 2.8, color: spec.accent, backgroundColor: Colors.black54),
                              ),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          // Theme label + status / Try 15s badge
          Row(children: [
            Expanded(
              child: Text(
                t(spec.nameEn, spec.nameBn),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            if (isPreviewingThis)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: spec.accent.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(99)),
                child: Text('👁 ${bnNum(previewSec)}s', style: TextStyle(color: spec.accent, fontSize: 10.5, fontWeight: FontWeight.w800)),
              )
            else if (active)
              Icon(Icons.check_circle_rounded, size: 16, color: spec.accent)
            else if (locked)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: amber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: amber.withValues(alpha: 0.35)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.visibility_rounded, size: 10.5, color: amber),
                  const SizedBox(width: 3),
                  Text(t('Try 15s', 'ট্রাই ১৫সে'), style: const TextStyle(color: amber, fontSize: 10, fontWeight: FontWeight.w800)),
                ]),
              )
            else
              const Icon(Icons.circle_outlined, size: 15, color: Colors.white38),
          ]),
        ]),
      ),
    );
  }
}

/// Janala Duo Pass checkout — opened by "Get Duo Pass" in Janala Together.
/// One clear page: what you get → 1. pay ৳price (Bank BanglaQR or bKash) → 2. send the TrxID / screenshot →
/// the pass starts. Same payment details and admin approval as Support (Admin → Support requests → Approve).
class DuoPassPage extends StatefulWidget {
  const DuoPassPage({super.key, this.price = 49});
  final int price;
  @override
  State<DuoPassPage> createState() => _DuoPassPageState();
}

class _DuoPassPageState extends State<DuoPassPage> {
  @override
  void initState() {
    super.initState();
    unawaited(SyncEngine.fetchSupportInfo());
    unawaited(SyncEngine.pull(force: true));
  }

  Future<void> _afterSubmit() async {
    await SyncEngine.pull(force: true);
    if (!mounted) return;
    final on = SyncEngine.isSupporterActive;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface800,
        icon: Icon(on ? Icons.celebration_rounded : Icons.hourglass_top_rounded, color: on ? bdGreen : amber, size: 40),
        title: Text(on ? t('Duo Pass is on!', 'Duo Pass চালু হয়েছে!') : t('Payment details sent', 'পেমেন্টের তথ্য পাঠানো হয়েছে'), textAlign: TextAlign.center),
        content: Text(
          on
              ? t('You can host movie nights now. We check your payment shortly; after that the pass runs for the whole month.',
                  'এখনই মুভি নাইট হোস্ট করতে পারবেন। আমরা শীঘ্রই পেমেন্ট যাচাই করব, তারপর পুরো মাস পাস চলবে।')
              : t('We check it shortly (usually within a few hours). Duo Pass turns on by itself — you will see it here and in Janala Together.',
                  'আমরা শীঘ্রই যাচাই করব (সাধারণত কয়েক ঘণ্টার মধ্যে)। Duo Pass নিজে থেকেই চালু হবে — এখানে আর জানালা একসাথে-তে দেখতে পাবেন।'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, height: 1.45),
        ),
        actions: [
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(on ? t('Start a movie night', 'মুভি নাইট শুরু করুন') : t('OK', 'ঠিক আছে')),
          ),
        ],
      ),
    );
    if (mounted && on) Navigator.of(context).maybePop();
  }

  Widget _step(int n, String title, String sub) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppTheme.accent, shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900)),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(sub, style: const TextStyle(color: Colors.white60, fontSize: 12.5, height: 1.45)),
              ],
            ]),
          ),
        ]),
      );

  Widget _perk(IconData i, String text) => Padding(
        padding: const EdgeInsets.only(top: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 17, color: amber),
          const SizedBox(width: 9),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final price = widget.price;
    final bnPrice = '$price'.replaceAllMapped(RegExp(r'\d'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current, SyncEngine.supporter, SyncEngine.supporterUntil, SyncEngine.pendingRequest, SyncEngine.supportInfo]),
      builder: (context, _) {
        final info = SyncEngine.supportInfo.value;
        final active = SyncEngine.isSupporterActive;
        final days = SyncEngine.supporterDaysLeft;
        final hasPay = info != null && (info.bkash.isNotEmpty || info.hasQr || info.hasBankQr);
        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(backgroundColor: AppTheme.surfaceBg, title: Text(t('Janala Duo Pass', 'জানালা Duo Pass'))),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 6, 16, 40), children: [
                // what you get
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    gradient: LinearGradient(colors: [AppTheme.accent.withValues(alpha: 0.30), amber.withValues(alpha: 0.16)]),
                    border: Border.all(color: amber.withValues(alpha: 0.35)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(t('৳$price', '৳$bnPrice'), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, height: 1)),
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(t('/ month · launch offer', '/ মাস · লঞ্চ অফার'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    _perk(Icons.groups_rounded, t('Host movie nights for up to 3 people (you + 2 friends)', 'সর্বোচ্চ ৩ জনের মুভি নাইট হোস্ট করুন (আপনি + ২ বন্ধু)')),
                    _perk(Icons.card_giftcard_rounded, t('Friends join free — only the host needs the pass', 'বন্ধুরা ফ্রি যোগ দেয় — পাস শুধু হোস্টের লাগে')),
                    _perk(Icons.devices_rounded, t('Works on up to 4 of your linked devices, on any internet', 'আপনার লিংক করা সর্বোচ্চ ৪টা ডিভাইসে, যেকোনো ইন্টারনেটে চলে')),
                  ]),
                ),
                if (active) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: bdGreen.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14), border: Border.all(color: bdGreen.withValues(alpha: 0.4))),
                    child: Row(children: [
                      const Icon(Icons.verified_rounded, color: bdGreen),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          days == null
                              ? t('Your Duo Pass is on.', 'আপনার Duo Pass চালু আছে।')
                              : t('Your Duo Pass is on — $days days left. Pay again any time to add a month.', 'আপনার Duo Pass চালু আছে — আরও $days দিন। আরেক মাস যোগ করতে যেকোনো সময় আবার পেমেন্ট করতে পারেন।'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ]),
                  ),
                ],
                _step(
                  1,
                  t('Send ৳$price', '৳$bnPrice পাঠান'),
                  info?.hasBankQr ?? false
                      ? t('Bank BanglaQR: scan it with your bank app, bKash, Nagad or Rocket and pay ৳$price. Or bKash: Send Money ৳$price to the number below.',
                          'ব্যাংক BanglaQR: আপনার ব্যাংক অ্যাপ, বিকাশ, নগদ বা রকেট দিয়ে স্ক্যান করে ৳$bnPrice দিন। অথবা বিকাশ: নিচের নম্বরে ৳$bnPrice Send Money করুন।')
                      : t('bKash: Send Money ৳$price to the number below (or scan the QR).', 'বিকাশ: নিচের নম্বরে ৳$bnPrice Send Money করুন (বা QR স্ক্যান করুন)।'),
                ),
                if (info != null && hasPay)
                  _DualSupportQrCard(hasBankQr: info.hasBankQr, hasBkashQr: info.hasQr, bkashNumber: info.bkash, qrSize: 190)
                else
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                _step(
                  2,
                  t('Send us the proof', 'প্রমাণটা পাঠান'),
                  t('The TrxID / bank reference from the payment message, or a screenshot.', 'পেমেন্টের মেসেজ থেকে TrxID / ব্যাংক রেফারেন্স, অথবা একটা স্ক্রিনশট।'),
                ),
                _SupportSubmitCard(duoPrice: price, onSubmitted: () => unawaited(_afterSubmit())),
                _step(
                  3,
                  t('Watch together', 'একসাথে দেখুন'),
                  t('The first time, the pass starts at once for 24 hours while we check. After we approve it (usually within a few hours) it runs for the whole month. No need to keep this page open.',
                      'প্রথমবার পাঠালে যাচাইয়ের সময়টুকুতে সাথে সাথে ২৪ ঘণ্টার জন্য পাস চালু হয়ে যায়। আমরা অ্যাপ্রুভ করলে (সাধারণত কয়েক ঘণ্টার মধ্যে) পুরো মাস চলবে। এই পেজ খুলে রাখার দরকার নেই।'),
                ),
                const SizedBox(height: 4),
                Text(
                  t('Problem with payment? Tell us on Telegram from Settings → Support / Feedback.', 'পেমেন্টে সমস্যা? Settings → Support / Feedback থেকে Telegram-এ জানান।'),
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  @override
  void initState() {
    super.initState();
    unawaited(SyncEngine.fetchSupportInfo());
    if (SyncEngine.paired.value) {
      unawaited(SyncEngine.pull(force: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current, AppTheme.previewLeft, SyncEngine.supporter, SyncEngine.supporterUntil, SyncEngine.pendingRequest, SyncEngine.supportInfo]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        final isSup = SyncEngine.isSupporterActive;
        final daysLeft = SyncEngine.supporterDaysLeft;
        final info = SyncEngine.supportInfo.value;
        final previewSec = AppTheme.previewLeft.value;

        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(
            backgroundColor: AppTheme.surfaceBg,
            surfaceTintColor: Colors.transparent,
            title: Row(children: [
              Flexible(child: Text(t('Support Janala & Themes', 'জানালা সাপোর্ট ও থিম'), overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 10),
              const SupporterBadge(compact: true),
            ]),
          ),
          body: Stack(children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(wide ? 24 : 16, 16, wide ? 24 : 16, previewSec > 0 ? 84 : 28),
                  children: [
                // Intro banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTheme.surface800,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: amber.withValues(alpha: 0.3)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.favorite_rounded, color: amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isSup
                              ? (daysLeft == null
                                  ? t('Active Supporter · Lifetime ✨', 'অ্যাক্টিভ সাপোর্টার · Lifetime ✨')
                                  : t('Active Supporter · $daysLeft days left ✨', 'অ্যাক্টিভ সাপোর্টার · ${bnNum(daysLeft)} দিন বাকি ✨'))
                              : t('100% Free & Ad-Free Forever', 'সবসময় ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text(
                      t(
                        (info?.noteEn.isNotEmpty ?? false)
                            ? info!.noteEn
                            : 'All movies, Live TV & Cross-Device Sync are 100% free. Voluntary support hides reminders for 30 days and unlocks the Supporter Badge + 5 extra themes across every linked device.',
                        (info?.noteBn.isNotEmpty ?? false)
                            ? info!.noteBn
                            : 'সব মুভি, লাইভ টিভি ও ক্রস-ডিভাইস সিংক ১০০% ফ্রি। স্বেচ্ছায় সাপোর্ট করলে পুরো ৩০ দিন রিমাইন্ডার পপআপ বন্ধ থাকে এবং সব লিংকড ডিভাইসে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।',
                      ),
                      style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.48),
                    ),
                  ]),
                ),
                const SizedBox(height: 20),

                // 6 Themes Grid with Mini UI Previews + 15s Live Try Preview
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(t('APP THEMES', 'অ্যাপ থিম'), style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6)),
                  Text(
                    isSup ? t('All 6 unlocked ✨', 'সব ৬টি আনলকড ✨') : t('Tap any locked theme to preview live (15s)', 'লকড থিমে ট্যাপ করে ১৫ সেকেন্ড লাইভ দেখুন'),
                    style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                  ),
                ]),
                const SizedBox(height: 10),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: kJanalaThemes.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: wide ? 3 : 2,
                    mainAxisExtent: wide ? 150 : 144,
                    mainAxisSpacing: 11,
                    crossAxisSpacing: 11,
                  ),
                  itemBuilder: (_, i) {
                    final th = kJanalaThemes[i];
                    final active = AppTheme.current.value == th.id;
                    final locked = !th.free && !isSup;
                    return _ThemeMiniCard(
                      spec: th,
                      active: active,
                      locked: locked,
                      previewSec: active ? previewSec : 0,
                      onTap: () {
                        if (locked) {
                          AppTheme.startPreview(th.id, seconds: 15);
                          toast(
                            context,
                            t(
                              '👁 Live preview: ${th.nameEn} for 15s — explore Home or Player!',
                              '👁 ১৫ সেকেন্ডের লাইভ প্রিভিউ: ${th.nameBn} — হোম বা প্লেয়ার ঘুরে দেখুন!',
                            ),
                          );
                          return;
                        }
                        AppTheme.setTheme(th.id);
                        toast(context, t('Theme applied: ${th.nameEn}', 'থিম চালু হয়েছে: ${th.nameBn}'));
                      },
                    );
                  },
                ),
                const SizedBox(height: 22),

                // Branded Dual QR Support Card (configured in Admin — never hardcoded in public repo!)
                if (info != null && (info.bkash.isNotEmpty || info.hasQr || info.hasBankQr)) ...[
                  Text(
                    info.hasBankQr
                        ? t('SUPPORT VIA BANK BANGLAQR OR BKASH', 'ব্যাংক BanglaQR ও বিকাশ-এর মাধ্যমে সাপোর্ট')
                        : t('SUPPORT VIA BKASH', 'বিকাশ-এর মাধ্যমে সাপোর্ট'),
                    style: const TextStyle(color: Color(0xFFE2136E), fontWeight: FontWeight.w900, fontSize: 12.5, letterSpacing: 0.7),
                  ),
                  const SizedBox(height: 6),
                  _supportPitchText(),
                  const SizedBox(height: 12),
                  _DualSupportQrCard(
                    hasBankQr: info.hasBankQr,
                    hasBkashQr: info.hasQr,
                    bkashNumber: info.bkash,
                    qrSize: wide ? 172 : 180,
                  ),
                  const SizedBox(height: 14),
                ],

                // Primary In-App TrxID Submission Card (1-click Admin Approve -> Auto-Unlock)
                if (!isSup) ...[
                  const _SupportSubmitCard(),
                  const SizedBox(height: 12),
                ],

                if (info != null && info.supporters.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(t('SUPPORTERS WALL ❤️', 'আমাদের সাপোর্টাররা ❤️'), style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final s in info.supporters)
                      Chip(
                        avatar: const Icon(Icons.auto_awesome_rounded, size: 14, color: amber),
                        label: Text(s.$1, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                        backgroundColor: AppTheme.surface800,
                        side: BorderSide(color: amber.withValues(alpha: 0.25)),
                      ),
                  ]),
                ],
              ],
            ),
              ),
            ),
            const ThemePreviewBanner(),
          ]),
        );
      },
    );
  }
}

/// Subtle pulsing ❤️ Support pill for the top-right corner of Home.
class SupportCornerPill extends StatefulWidget {
  const SupportCornerPill({super.key});
  @override
  State<SupportCornerPill> createState() => _SupportCornerPillState();
}

class _SupportCornerPillState extends State<SupportCornerPill> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (_, __, ___) {
        return AnimatedBuilder(
          animation: _pulse,
          builder: (_, child) {
            final v = _pulse.value;
            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(99),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFFE2136E).withValues(alpha: 0.22 + v * 0.32),
                    blurRadius: 8 + v * 8,
                    spreadRadius: v * 1.2,
                  ),
                ],
              ),
              child: child,
            );
          },
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
              child: Ink(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFE2136E), Color(0xFFB91C1C)]),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.favorite_rounded, size: 14, color: Colors.white),
                  const SizedBox(width: 5),
                  Text(t('Support', 'সাপোর্ট'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Crisp vector bKash origami bird emblem rendered in signature #E2136E magenta on a white badge.
class _BkashLogoMark extends StatelessWidget {
  const _BkashLogoMark({this.size = 42});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [BoxShadow(color: const Color(0xFFE2136E).withValues(alpha: 0.35), blurRadius: 10)],
      ),
      child: CustomPaint(painter: _BkashBirdPainter()),
    );
  }
}

class _BkashBirdPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final dark = Paint()..color = const Color(0xFFD12053);
    final bright = Paint()..color = const Color(0xFFE2136E);
    final deep = Paint()..color = const Color(0xFF9E1540);

    canvas.drawPath(
      Path()
        ..moveTo(w * 0.22, h * 0.22)
        ..lineTo(w * 0.54, h * 0.48)
        ..lineTo(w * 0.44, h * 0.56)
        ..close(),
      bright,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.54, h * 0.48)
        ..lineTo(w * 0.80, h * 0.34)
        ..lineTo(w * 0.64, h * 0.64)
        ..close(),
      dark,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.44, h * 0.56)
        ..lineTo(w * 0.64, h * 0.64)
        ..lineTo(w * 0.34, h * 0.80)
        ..close(),
      bright,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.72, h * 0.38)
        ..lineTo(w * 0.84, h * 0.36)
        ..lineTo(w * 0.76, h * 0.45)
        ..close(),
      deep,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Branded, eye-catching bKash Pink card with 1-tap animated Copy -> Copied ✓ feedback.
class _BkashPayCard extends StatefulWidget {
  const _BkashPayCard({required this.number, this.compact = false});
  final String number;
  final bool compact;

  @override
  State<_BkashPayCard> createState() => _BkashPayCardState();
}

class _BkashPayCardState extends State<_BkashPayCard> {
  bool _copied = false;

  String _prettyNumber(String raw) {
    final d = raw.replaceAll(RegExp(r'\D'), '');
    if (d.length == 11) return '${d.substring(0, 5)}-${d.substring(5)}';
    return raw;
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.number));
    setState(() => _copied = true);
    toast(context, t('bKash number copied: ${widget.number} ✓', 'বিকাশ নম্বর কপি হয়েছে: ${widget.number} ✓'));
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(widget.compact ? 12 : 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFE2136E).withValues(alpha: 0.24),
            AppTheme.surface800,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2136E).withValues(alpha: 0.65), width: 1.5),
        boxShadow: [
          BoxShadow(color: const Color(0xFFE2136E).withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 4)),
        ],
      ),
      child: Row(children: [
        _BkashLogoMark(size: widget.compact ? 42 : 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const Text('bKash', style: TextStyle(color: Color(0xFFFF4D94), fontWeight: FontWeight.w900, fontSize: 14.5, height: 1.1)),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xFFE2136E).withValues(alpha: 0.24), borderRadius: BorderRadius.circular(99)),
              child: Text(
                t('Send Money · Personal', 'সেন্ড মানি · পার্সোনাল'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                _prettyNumber(widget.number),
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: widget.compact ? 16 : 17.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.9,
                  color: Colors.white,
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _copied ? bdGreen : const Color(0xFFE2136E),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            minimumSize: Size.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: _copy,
          child: Text(
            _copied ? t('Copied ✓', 'কপি হয়েছে ✓') : t('Copy', 'কপি'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
      ]),
    );
  }
}

class _DualSupportQrCard extends StatefulWidget {
  const _DualSupportQrCard({
    required this.hasBankQr,
    required this.hasBkashQr,
    this.bkashNumber = '',
    this.compact = false,
    this.qrSize = 175,
  });
  final bool hasBankQr;
  final bool hasBkashQr;
  final String bkashNumber;
  final bool compact;
  final double qrSize;

  @override
  State<_DualSupportQrCard> createState() => _DualSupportQrCardState();
}

class _DualSupportQrCardState extends State<_DualSupportQrCard> {
  late bool _bankSelected = widget.hasBankQr;

  @override
  Widget build(BuildContext context) {
    final hasBkashTab = widget.hasBkashQr || widget.bkashNumber.isNotEmpty;
    final isBank = _bankSelected && widget.hasBankQr ? true : !hasBkashTab;
    final showQrImg = isBank ? widget.hasBankQr : widget.hasBkashQr;
    final url = isBank ? SyncEngine.supportBankQrUrl : SyncEngine.supportQrUrl;
    final accentColor = isBank ? const Color(0xFF10B981) : const Color(0xFFE2136E);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.hasBankQr && hasBkashTab) ...[
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _bankSelected = true),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                      decoration: BoxDecoration(
                        color: isBank ? const Color(0xFF10B981).withValues(alpha: 0.22) : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: isBank ? Border.all(color: const Color(0xFF34D399).withValues(alpha: 0.5)) : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '🏦 ${t('Bank BanglaQR', 'ব্যাংক BanglaQR')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: isBank ? const Color(0xFF6EE7B7) : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => setState(() => _bankSelected = false),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                      decoration: BoxDecoration(
                        color: !isBank ? const Color(0xFFE2136E).withValues(alpha: 0.24) : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: !isBank ? Border.all(color: const Color(0xFFF472B6).withValues(alpha: 0.5)) : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '📱 ${t('bKash', 'বিকাশ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: !isBank ? const Color(0xFFF9A8D4) : Colors.white70,
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 10),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: accentColor.withValues(alpha: 0.4)),
            ),
            child: Text(
              isBank
                  ? t('✨ Zero Fee · Bank BanglaQR', '✨ ০ চার্জ · Bank BanglaQR')
                  : t('📱 bKash Personal · Send Money', '📱 bKash পার্সোনাল · Send Money'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isBank ? const Color(0xFF6EE7B7) : const Color(0xFFF9A8D4),
              ),
            ),
          ),
          if (showQrImg) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Image.network(
                url,
                key: ValueKey(url),
                width: widget.qrSize,
                height: widget.qrSize,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isBank
                  ? t('Scan with any Bank app', 'যেকোনো ব্যাংক অ্যাপ দিয়ে স্ক্যান করুন')
                  : t('Scan with bKash app', 'bKash অ্যাপ দিয়ে স্ক্যান করুন'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 11.5),
            ),
          ],
          if (!isBank && widget.bkashNumber.isNotEmpty) ...[
            const SizedBox(height: 10),
            _BkashPayCard(number: widget.bkashNumber, compact: widget.compact),
          ],
        ],
      ),
    );
  }
}

/// Targeted one-time dialog shown ONLY to the user whose feedback received a personal reply from the Janala Admin.
Future<void> showFeedbackReplyDialog(
  BuildContext context, {
  required String originalMessage,
  required String reply,
  String? userName,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppTheme.current]),
      builder: (_, __) {
        final bn = AppState.lang.value == 'bn';
        final accent = AppTheme.accent;
        final cleanName = (userName ?? '').trim();
        final heading = cleanName.isNotEmpty
            ? (bn ? 'হ্যালো $cleanName, আপনার মেসেজের জবাব এসেছে!' : 'Hi $cleanName, we replied to you!')
            : (bn ? 'আপনার ফিডব্যাকের জবাব এসেছে!' : 'We replied to your feedback!');
        return Dialog(
          backgroundColor: AppTheme.surface900,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: amber.withValues(alpha: 0.42)),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 440, maxHeight: MediaQuery.sizeOf(ctx).height * 0.85),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _AnimatedGradientRibbon(height: 9),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _StaggerReveal(
                            index: 0,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFFE50914)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFEC4899).withValues(alpha: 0.28),
                                        blurRadius: 14,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: const Icon(Icons.mark_chat_read_rounded, color: Colors.white, size: 22),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t('PERSONAL REPLY · JANALA TEAM', 'জানালা টিমের ব্যক্তিগত উত্তর'),
                                        style: const TextStyle(
                                          color: amber,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        heading,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          height: 1.25,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const PopupLangToggle(),
                              ],
                            ),
                          ),
                          if (originalMessage.trim().isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _StaggerReveal(
                              index: 1,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.045),
                                    border: Border(
                                      left: BorderSide(color: amber.withValues(alpha: 0.85), width: 3.5),
                                    ),
                                  ),
                                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        t('YOUR FEEDBACK', 'আপনার পাঠানো মেসেজ'),
                                        style: const TextStyle(
                                          color: Colors.white54,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.6,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '“$originalMessage”',
                                        style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 13,
                                          height: 1.45,
                                          fontStyle: FontStyle.italic,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          _StaggerReveal(
                            index: 2,
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    amber.withValues(alpha: 0.14),
                                    const Color(0xFFEC4899).withValues(alpha: 0.09),
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: amber.withValues(alpha: 0.34)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    reply,
                                    style: const TextStyle(
                                      color: Color(0xFFFFFBEB),
                                      fontSize: 14.5,
                                      height: 1.55,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: Text(
                                      t('— Janala Team ❤️', '— জানালা টিম ❤️'),
                                      style: TextStyle(
                                        color: amber.withValues(alpha: 0.9),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          _StaggerReveal(
                            index: 3,
                            child: SizedBox(
                              width: double.infinity,
                              child: FilledButton(
                                autofocus: true,
                                style: FilledButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                onPressed: () => Navigator.of(ctx).pop(),
                                child: Text(
                                  t('Got it, thanks ✓', 'ধন্যবাদ, বুঝেছি ✓'),
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// Sleek floating corner pill showing both ❤️ Support & 💬 Feedback across browsing screens
/// (automatically hidden on Live TV, Movie/Series PlayerScreen, and Android TV).
class FloatingSupportFeedbackDock extends StatelessWidget {
  const FloatingSupportFeedbackDock({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => SupportPopup.show(context),
        borderRadius: BorderRadius.circular(999),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xE812121A),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x66F472B6)),
            boxShadow: const [
              BoxShadow(color: Color(0xA6000000), blurRadius: 22, offset: Offset(0, 8)),
            ],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const Text('❤️', style: TextStyle(fontSize: 12.5)),
            const SizedBox(width: 5),
            Text(
              t('Support', 'সাপোর্ট'),
              style: const TextStyle(color: Color(0xFFF9A8D4), fontSize: 12, fontWeight: FontWeight.w800),
            ),
            Container(
              width: 1,
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              color: Colors.white24,
            ),
            const Text('💬', style: TextStyle(fontSize: 12.5)),
            const SizedBox(width: 5),
            Text(
              t('Feedback', 'ফিডব্যাক'),
              style: const TextStyle(color: Color(0xFF7DD3FC), fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Smooth flowing multi-color gradient ribbon pinned at the top of popups.
/// Automatically stays static on low-RAM Android TVs to keep 0% idle GPU overhead.
class _AnimatedGradientRibbon extends StatefulWidget {
  const _AnimatedGradientRibbon({this.height = 9});
  final double height;

  @override
  State<_AnimatedGradientRibbon> createState() => _AnimatedGradientRibbonState();
}

class _AnimatedGradientRibbonState extends State<_AnimatedGradientRibbon> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void initState() {
    super.initState();
    if (!AppState.tv) {
      _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))..repeat();
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _ctrl;
    if (c == null) {
      return Container(
        height: widget.height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [brand, amber, bdGreen, Color(0xFF38BDF8)]),
        ),
      );
    }
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: c,
        builder: (_, __) {
          final shift = c.value * 2.0 - 1.0;
          return Container(
            height: widget.height,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-1.5 + shift * 1.5, 0),
                end: Alignment(1.5 + shift * 1.5, 0),
                tileMode: TileMode.mirror,
                colors: const [brand, amber, bdGreen, Color(0xFF38BDF8), brand],
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x40F59E0B), blurRadius: 12, offset: Offset(0, 2)),
              ],
            ),
          );
        },
      ),
    );
  }
}
