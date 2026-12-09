/// QR Device Pairing (Link Devices), Voluntary Supporter & Themes UI for Janala Next.
/// Responsive across Android Phone/Tablet, Windows PC, and Android TV (D-pad remote focus).
library;

import 'dart:async';

import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';

import '../engine/sync.dart';
import 'app.dart';
import 'qr.dart';
import 'settings.dart' show telegram;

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
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface900,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: amber.withValues(alpha: 0.28)),
        ),
        child: Row(children: [
          const Icon(Icons.favorite_rounded, color: amber, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('Enjoying Janala? 100% Free & Ad-Free.', 'জানালা ভালো লাগছে? ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত।'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              const SizedBox(height: 2),
              Text(t('Voluntary support unlocks Supporter badge & 5 extra themes.', 'স্বেচ্ছায় সাপোর্ট করলে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            style: FilledButton.styleFrom(backgroundColor: amber.withValues(alpha: 0.16), foregroundColor: amber, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8)),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
            child: Text(t('Support', 'সাপোর্ট'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
          IconButton(
            tooltip: t('Dismiss', 'বন্ধ করুন'),
            icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white54),
            onPressed: SyncEngine.dismissNudge,
          ),
        ]),
      ),
    );
  }
}

class LinkDevicesPage extends StatefulWidget {
  const LinkDevicesPage({super.key});
  @override
  State<LinkDevicesPage> createState() => _LinkDevicesPageState();
}

class _LinkDevicesPageState extends State<LinkDevicesPage> {
  final _codeCtrl = TextEditingController();
  bool _showCodeInput = false;
  bool _showBackupCode = false;
  bool _busy = false;
  String? _roomKey;

  @override
  void initState() {
    super.initState();
    _initRoom();
  }

  Future<void> _initRoom() async {
    final k = SyncEngine.syncKey;
    if (k != null && k.isNotEmpty) {
      setState(() => _roomKey = k);
      unawaited(SyncEngine.pull(force: true));
      unawaited(SyncEngine.createPairPin());
    } else if (isDesktop || AppState.tv) {
      // On PC & TV, show a ready-to-scan QR + 4-digit code immediately!
      final created = await SyncEngine.ensureRoom();
      if (mounted) setState(() => _roomKey = created);
      unawaited(SyncEngine.createPairPin());
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pairFromInput() async {
    final raw = _codeCtrl.text.trim();
    if (raw.isEmpty) return;
    setState(() => _busy = true);
    final (ok, msg) = await SyncEngine.pairWithInputResult(raw);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _roomKey = SyncEngine.syncKey;
        _codeCtrl.clear();
        _showCodeInput = false;
      }
    });
    if (ok) unawaited(SyncEngine.createPairPin());
    toast(context, msg, ok: ok);
  }

  Future<void> _generateQr() async {
    final k = await SyncEngine.ensureRoom();
    if (mounted) setState(() => _roomKey = k);
    unawaited(SyncEngine.createPairPin());
  }

  Future<void> _scanQr(BuildContext context) async {
    if (_busy) return;
    final raw = await SyncEngine.scanQrCamera();
    if (!mounted || raw == null || raw.trim().isEmpty) return;
    setState(() => _busy = true);
    final (ok, msg) = await SyncEngine.pairWithInputResult(raw);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _roomKey = SyncEngine.syncKey;
        _showCodeInput = false;
      }
    });
    if (ok) unawaited(SyncEngine.createPairPin());
    toast(context, msg, ok: ok);
  }

  Future<void> _unlink() async {
    await SyncEngine.unlink();
    if (!mounted) return;
    setState(() {
      _roomKey = null;
      _showBackupCode = false;
    });
    toast(context, t('Unlinked this device. Local watch history was kept.', 'ডিভাইস আনলিংক হয়েছে। লোকাল হিস্ট্রি নিরাপদ আছে।'));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        AppState.lang,
        AppTheme.current,
        SyncEngine.paired,
        SyncEngine.syncing,
        SyncEngine.devices,
        SyncEngine.pairPin,
      ]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        final accent = AppTheme.accent;
        final paired = SyncEngine.paired.value;
        final devs = SyncEngine.devices.value;
        final key = _roomKey ?? SyncEngine.syncKey;
        final pin = SyncEngine.pairPin.value;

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
                  icon: SyncEngine.syncing.value
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bdGreen))
                      : const Icon(Icons.sync_rounded),
                  onPressed: () async {
                    final ok = await SyncEngine.pushNow();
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
                            Expanded(child: _pairingControls(context, key, accent, paired)),
                          ])
                        : Column(children: [
                            if (key != null) ...[
                              _qrAndPinBlock(context, key, pin, accent, 180),
                              const SizedBox(height: 16),
                            ],
                            _pairingControls(context, key, accent, paired),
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
            onPressed: () => SyncEngine.createPairPin(refresh: true),
          ),
        ]),
      ),
    ]);
  }

  Widget _pairingControls(BuildContext context, String? key, Color accent, bool paired) {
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
            onPressed: _busy ? null : () => _scanQr(context),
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
          OutlinedButton.icon(
            onPressed: SyncEngine.syncing.value
                ? null
                : () async {
                    final ok = await SyncEngine.pushNow();
                    if (context.mounted) {
                      toast(context, ok ? t('Synced just now ✓', 'এইমাত্র সিংক হয়েছে ✓') : t('Could not sync right now', 'এখন সিংক করা যায়নি'), ok: ok);
                    }
                  },
            icon: const Icon(Icons.sync_rounded, size: 17),
            label: Text(t('Sync now', 'এখন সিংক করুন')),
          ),
        if (key != null)
          OutlinedButton.icon(
            onPressed: () => setState(() => _showBackupCode = !_showBackupCode),
            icon: const Icon(Icons.key_rounded, size: 17),
            label: Text(_showBackupCode ? t('Hide Backup', 'ব্যাকআপ লুকান') : t('Backup Key', 'ব্যাকআপ কী')),
          ),
        if (paired)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFF87171)),
            onPressed: _unlink,
            icon: const Icon(Icons.link_off_rounded, size: 17),
            label: Text(t('Unlink', 'আনলিংক')),
          ),
      ]),

      if (_showBackupCode && key != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppTheme.surface900, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t('Permanent Backup Key (for future restore):', 'স্থায়ী ব্যাকআপ কী (ভবিষ্যতে রিস্টোরের জন্য):'), style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
                const SizedBox(height: 4),
                SelectableText(SyncEngine.formatCode(key), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 1)),
              ]),
            ),
            IconButton(
              tooltip: t('Copy backup key', 'ব্যাকআপ কী কপি'),
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: SyncEngine.formatCode(key)));
                toast(context, t('Backup key copied ✓', 'ব্যাকআপ কী কপি হয়েছে ✓'));
              },
            ),
          ]),
        ),
      ],

      if (_showCodeInput) ...[
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _codeCtrl,
              keyboardType: TextInputType.text,
              decoration: InputDecoration(
                hintText: t('Enter 4-digit code (e.g. 4829) or backup key', '৪ ডিজিট কোড (যেমন 4829) বা ব্যাকআপ কী'),
                filled: true,
                fillColor: AppTheme.surface900,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 1.2),
              onSubmitted: (_) => _pairFromInput(),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
            onPressed: _busy ? null : _pairFromInput,
            child: _busy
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

/// Polite Support popup: never shown in the first 3 days, max once every 7 days, never for active Supporters or pending requests.
class SupportPopup {
  static bool _showing = false;

  static Future<void> maybeShow(BuildContext context) async {
    if (_showing || !SyncEngine.shouldShowSupportPopup()) return;
    final info = await SyncEngine.fetchSupportInfo();
    final hasPay = info.bkash.isNotEmpty || info.nagad.isNotEmpty || info.bmac.isNotEmpty || info.hasQr;
    if (!hasPay || !context.mounted) return;
    SyncEngine.markSupportPopupShown();
    await show(context);
  }

  static Future<void> show(BuildContext context) async {
    if (_showing || !context.mounted) return;
    _showing = true;
    unawaited(SyncEngine.fetchSupportInfo());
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
        return Dialog(
          backgroundColor: AppTheme.surface900,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: amber.withValues(alpha: 0.35))),
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    height: 5,
                    decoration: const BoxDecoration(gradient: LinearGradient(colors: [brand, amber, bdGreen])),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                          child: const Icon(Icons.favorite_rounded, color: amber, size: 22),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t('Keep Janala 100% Free & Ad-Free', 'জানালা ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখুন'),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)),
                            Text(t('Voluntary monthly support · hides popup all month', 'স্বেচ্ছায় সাপোর্ট · পুরো মাস পপআপ বন্ধ থাকবে'),
                                style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          ]),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Text(
                        t(
                          'Janala has zero ads & zero subscriptions. Voluntary support helps pay for servers & domain — once verified, this popup stays hidden for 30 days and unlocks 5 extra themes + Supporter badge across all your devices.',
                          'জানালায় কোনো বিজ্ঞাপন বা সাবস্ক্রিপশন নেই। স্বেচ্ছায় সাপোর্ট করলে সার্ভার ও ডোমেইন খরচ চালানো সহজ হয় — ভেরিফাই হলেই পুরো ৩০ দিন এই পপআপ আর আসবে না, আর আপনার সব ডিভাইসে ৫টি থিম ও Supporter ব্যাজ আনলক হবে।',
                        ),
                        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.48),
                      ),
                      const SizedBox(height: 14),
                      if (info != null && info.hasQr) ...[
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                            child: Image.network(SyncEngine.supportQrUrl, width: 155, height: 155, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Center(child: Text(t('Scan with bKash / Nagad app', 'bKash / Nagad অ্যাপ দিয়ে স্ক্যান করুন'), style: const TextStyle(color: Colors.white54, fontSize: 11.5))),
                        const SizedBox(height: 12),
                      ],
                      if (info != null && info.bkash.isNotEmpty) _miniCopyRow(context, 'bKash (Personal)', info.bkash, const Color(0xFFE2136E)),
                      if (info != null && info.nagad.isNotEmpty) _miniCopyRow(context, 'Nagad (Personal)', info.nagad, const Color(0xFFF97316)),
                      if (info != null && info.bmac.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton.icon(
                            onPressed: () => openUrl(info.bmac),
                            icon: const Icon(Icons.coffee_rounded, size: 17, color: amber),
                            label: Text(t('Buy Me a Coffee', 'Buy Me a Coffee')),
                          ),
                        ),
                      const SizedBox(height: 6),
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
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _miniCopyRow(BuildContext context, String label, String number, Color c) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w800)),
            Text(number, style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 14)),
          ]),
        ),
        FilledButton.tonal(
          style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), minimumSize: Size.zero),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: number));
            toast(context, t('$label copied ✓', '$label কপি হয়েছে ✓'));
          },
          child: Text(t('Copy', 'কপি'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

/// Reusable in-app TrxID / last-4 submission card (auto-links device room so Admin 1-click approve unlocks everywhere).
class _SupportSubmitCard extends StatefulWidget {
  const _SupportSubmitCard({this.compact = false, this.onSubmitted});
  final bool compact;
  final VoidCallback? onSubmitted;

  @override
  State<_SupportSubmitCard> createState() => _SupportSubmitCardState();
}

class _SupportSubmitCardState extends State<_SupportSubmitCard> {
  String _method = 'bkash';
  final _trxCtrl = TextEditingController();
  final _amtCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _sending = false;
  bool _checking = false;
  bool _forceForm = false;

  @override
  void dispose() {
    _trxCtrl.dispose();
    _amtCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _sending = true);
    final (ok, msg) = await SyncEngine.submitSupportRequest(
      method: _method,
      trxId: _trxCtrl.text,
      amount: _amtCtrl.text,
      wallName: _nameCtrl.text,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    toast(context, msg);
    if (ok) {
      _trxCtrl.clear();
      _amtCtrl.clear();
      _forceForm = false;
      widget.onSubmitted?.call();
    }
  }

  Future<void> _checkStatus() async {
    setState(() => _checking = true);
    await SyncEngine.pull(force: true);
    if (!mounted) return;
    setState(() => _checking = false);
    if (SyncEngine.isSupporterActive) {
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
                t(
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
            Text(t('Verify Your Support (Auto-Unlock)', 'সাপোর্ট ভেরিফাই করুন (অটো-আনলক)'),
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: widget.compact ? 14 : 15)),
            const SizedBox(height: 4),
            Text(
              t(
                'Sent via bKash/Nagad? Submit your TrxID or last 4 digits — once approved, all 5 themes unlock automatically.',
                'bKash/Nagad-এ পাঠিয়ে থাকলে TrxID বা শেষ ৪ ডিজিট দিন — অ্যাপ্রুভ করলেই ৫টি থিম অটো আনলক হবে ও পুরো মাস পপআপ বন্ধ থাকবে।',
              ),
              style: const TextStyle(color: Colors.white60, fontSize: 12, height: 1.4),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, children: [
              for (final (id, label, color) in [
                ('bkash', 'bKash', const Color(0xFFE2136E)),
                ('nagad', 'Nagad', const Color(0xFFF97316)),
              ])
                ChoiceChip(
                  label: Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: _method == id ? Colors.white : Colors.white70)),
                  selected: _method == id,
                  selectedColor: color,
                  backgroundColor: AppTheme.surface900,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _method = id),
                ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: _trxCtrl,
              decoration: InputDecoration(
                hintText: t('TrxID or last 4 digits (e.g. 9A8B7C or 4821)', 'TrxID অথবা শেষ ৪ ডিজিট (যেমন 9A8B7C বা 4821)'),
                filled: true,
                fillColor: AppTheme.surface900,
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _amtCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: t('Amount ৳ (opt)', 'টাকা ৳ (ঐচ্ছিক)'),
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
                label: Text(t('Submit for Verification', 'ভেরিফিকেশনের জন্য পাঠান'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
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

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _redeeming = false;
  bool _showCodeBox = false;

  @override
  void initState() {
    super.initState();
    unawaited(SyncEngine.fetchSupportInfo());
    if (SyncEngine.paired.value) {
      unawaited(SyncEngine.pull(force: true));
    }
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    setState(() => _redeeming = true);
    final (ok, msg) = await SyncEngine.redeemSupporterCode(_codeCtrl.text, wallName: _nameCtrl.text);
    if (!mounted) return;
    setState(() => _redeeming = false);
    if (ok) {
      _codeCtrl.clear();
      _nameCtrl.clear();
    }
    toast(context, msg);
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
        final accent = AppTheme.accent;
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
            actions: [
              IconButton(
                tooltip: t('Preview Support Popup', 'সাপোর্ট পপআপ প্রিভিউ'),
                icon: const Icon(Icons.campaign_outlined, size: 21),
                onPressed: () => SupportPopup.show(context),
              ),
              const SizedBox(width: 6),
            ],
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

                // Dynamic Support Payment Options (configured in Admin — never hardcoded in public repo!)
                if (info != null && (info.bkash.isNotEmpty || info.nagad.isNotEmpty || info.bmac.isNotEmpty || info.hasQr)) ...[
                  Text(t('HOW TO SUPPORT', 'যেভাবে সাপোর্ট করবেন'), style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6)),
                  const SizedBox(height: 10),
                  if (wide && info.hasQr)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                        child: Column(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(8),
                              child: Image.network(SyncEngine.supportQrUrl, width: 156, height: 156, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(t('Scan with bKash / Nagad', 'bKash / Nagad দিয়ে স্ক্যান'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ]),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (info.bkash.isNotEmpty) _payTile(context, 'bKash (Personal)', info.bkash, const Color(0xFFE2136E), copy: true),
                          if (info.nagad.isNotEmpty) _payTile(context, 'Nagad (Personal)', info.nagad, const Color(0xFFF97316), copy: true),
                          if (info.bmac.isNotEmpty) _payTile(context, 'Buy Me a Coffee', info.bmac, amber, copy: false),
                        ]),
                      ),
                    ])
                  else ...[
                    if (info.hasQr)
                      Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                        child: Column(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              color: Colors.white,
                              padding: const EdgeInsets.all(8),
                              child: Image.network(SyncEngine.supportQrUrl, width: 170, height: 170, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(t('Scan QR with bKash / Nagad app', 'bKash / Nagad অ্যাপ দিয়ে QR স্ক্যান করুন'), style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                        ]),
                      ),
                    if (info.bkash.isNotEmpty) _payTile(context, 'bKash (Personal)', info.bkash, const Color(0xFFE2136E), copy: true),
                    if (info.nagad.isNotEmpty) _payTile(context, 'Nagad (Personal)', info.nagad, const Color(0xFFF97316), copy: true),
                    if (info.bmac.isNotEmpty) _payTile(context, 'Buy Me a Coffee', info.bmac, amber, copy: false),
                  ],
                  const SizedBox(height: 14),
                ],

                // Primary In-App TrxID Submission Card (1-click Admin Approve -> Auto-Unlock)
                if (!isSup) ...[
                  const _SupportSubmitCard(),
                  const SizedBox(height: 12),
                ],

                // Backup: Collapsible Redeem Supporter Code (SUP-XXXX-XXXX)
                Container(
                  decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white12)),
                  child: Column(children: [
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.key_rounded, size: 19, color: Colors.white70),
                      title: Text(t('Have a Supporter Code (SUP-…)?', 'Supporter কোড (SUP-…) আছে?'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      trailing: Icon(_showCodeBox ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                      onTap: () => setState(() => _showCodeBox = !_showCodeBox),
                    ),
                    if (_showCodeBox)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          TextField(
                            controller: _codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              hintText: 'SUP-XXXX-XXXX',
                              filled: true,
                              fillColor: AppTheme.surface900,
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
                            ),
                            style: const TextStyle(fontFamily: 'monospace', letterSpacing: 1.5),
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _nameCtrl,
                            decoration: InputDecoration(
                              hintText: t('Your name for Supporters Wall (optional)', 'Supporters Wall-এ দেখানোর নাম (ঐচ্ছিক)'),
                              filled: true,
                              fillColor: AppTheme.surface900,
                              isDense: true,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: const BorderSide(color: Colors.white24)),
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                            onPressed: _redeeming ? null : _redeem,
                            child: _redeeming
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : Text(t('Redeem Code', 'কোড অ্যাক্টিভ করুন')),
                          ),
                        ]),
                      ),
                  ]),
                ),

                if (info != null && info.telegram.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => openUrl(info.telegram.isNotEmpty ? info.telegram : telegram),
                      icon: const Icon(Icons.send_rounded, size: 15, color: Color(0xFF38BDF8)),
                      label: Text(t('Need help? Contact on Telegram', 'সাহায্য লাগলে Telegram-এ মেসেজ দিন'),
                          style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12.5)),
                    ),
                  ),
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

  Widget _payTile(BuildContext context, String label, String val, Color c, {required bool copy}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white10)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 13)),
            const SizedBox(height: 2),
            Text(val, style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5, color: Colors.white)),
          ]),
        ),
        FilledButton.tonal(
          onPressed: () {
            if (copy) {
              Clipboard.setData(ClipboardData(text: val));
              toast(context, t('$label copied ✓', '$label কপি হয়েছে ✓'));
            } else {
              openUrl(val);
            }
          },
          child: Text(copy ? t('Copy', 'কপি') : t('Open', 'খুলুন')),
        ),
      ]),
    );
  }
}
