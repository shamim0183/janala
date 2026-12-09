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
    } else if (isDesktop || AppState.tv) {
      // On PC & TV, show a ready-to-scan QR immediately!
      final created = await SyncEngine.ensureRoom();
      if (mounted) setState(() => _roomKey = created);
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
    final ok = await SyncEngine.pairWithInput(raw);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _roomKey = SyncEngine.syncKey;
        _codeCtrl.clear();
        _showCodeInput = false;
      }
    });
    toast(
      context,
      ok
          ? t('Devices linked! Continue Watching & Watchlist synced.', 'ডিভাইস লিংক হয়েছে! Continue Watching ও Watchlist সিংক সম্পন্ন।')
          : t('Invalid pair code or offline. Please check and try again.', 'কোড সঠিক নয় বা ইন্টারনেট নেই। আবার চেষ্টা করুন।'),
    );
  }

  Future<void> _pasteAndPair() async {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final txt = clip?.text?.trim() ?? '';
    if (txt.isEmpty) {
      if (mounted) toast(context, t('Clipboard is empty', 'ক্লিপবোর্ড খালি'));
      return;
    }
    _codeCtrl.text = txt;
    await _pairFromInput();
  }

  Future<void> _generateQr() async {
    final k = await SyncEngine.ensureRoom();
    if (mounted) setState(() => _roomKey = k);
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
      listenable: Listenable.merge([AppState.lang, AppTheme.current, SyncEngine.paired, SyncEngine.syncing, SyncEngine.devices]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        final accent = AppTheme.accent;
        final paired = SyncEngine.paired.value;
        final devs = SyncEngine.devices.value;
        final key = _roomKey ?? SyncEngine.syncKey;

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
                      toast(context, ok ? t('Synced just now ✓', 'এইমাত্র সিংক হয়েছে ✓') : t('Could not sync right now', 'এখন সিংক করা যায়নি'));
                    }
                  },
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: ListView(
            padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: 16),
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
                        'No account or login needed. Scan the QR code with your phone camera (or paste the pair code) to sync Continue Watching, exact playback position, last episode & Watchlist across PC, Android & TV.',
                        'কোনো অ্যাকাউন্ট বা লগইন ছাড়াই! ফোনের ক্যামেরা দিয়ে QR স্ক্যান করুন (অথবা পেয়ার কোড দিন) — PC, Android ফোন/ট্যাবলেট আর টিভিতে Continue Watching, ঠিক যেখানে থেমেছিলেন আর Watchlist অটোমেটিক সিংক থাকবে।',
                      ),
                      style: const TextStyle(color: Colors.white60, fontSize: 13.5, height: 1.45),
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                const SyncStatusPill(),
              ]),
              const SizedBox(height: 20),

              // Main QR + Action Card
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
                          Column(children: [
                            QrCodeView(data: SyncEngine.qrPayloadFor(key), size: AppState.tv ? 210 : 185, accent: accent),
                            const SizedBox(height: 10),
                            Text(t('Point phone camera at QR', 'ফোনের ক্যামেরা দিয়ে QR স্ক্যান করুন'), style: const TextStyle(color: Colors.white60, fontSize: 12)),
                          ]),
                          const SizedBox(width: 28),
                        ],
                        Expanded(child: _pairingControls(context, key, accent, paired)),
                      ])
                    : Column(children: [
                        if (key != null) ...[
                          QrCodeView(data: SyncEngine.qrPayloadFor(key), size: 175, accent: accent),
                          const SizedBox(height: 10),
                          Text(
                            t('Scan this QR from another phone camera to link instantly', 'অন্য ফোনের ক্যামেরা দিয়ে এই QR স্ক্যান করলেই লিংক হবে'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white60, fontSize: 12),
                          ),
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
        );
      },
    );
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
          '1. Scan the QR code shown on your PC or TV using your phone camera — Janala Next opens and pairs automatically.\n2. Or copy the Pair Code and paste it on your other device.',
          '১. PC বা TV-র স্ক্রিনে থাকা QR কোড ফোনের ক্যামেরা দিয়ে স্ক্যান করলেই Janala Next খুলে অটোমেটিক পেয়ার হয়ে যাবে।\n২. অথবা পেয়ার কোড কপি করে অন্য ডিভাইসে পেস্ট করুন।',
        ),
        style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
      ),
      const SizedBox(height: 16),
      Wrap(spacing: 10, runSpacing: 10, children: [
        if (key == null)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
            onPressed: _generateQr,
            icon: const Icon(Icons.qr_code_2_rounded, size: 18),
            label: Text(t('Show My QR Code', 'আমার QR কোড দেখুন')),
          ),
        FilledButton.tonalIcon(
          onPressed: () => setState(() => _showCodeInput = !_showCodeInput),
          icon: const Icon(Icons.link_rounded, size: 18),
          label: Text(t('Enter Pair Code', 'পেয়ার কোড দিন')),
        ),
        if (!AppState.tv)
          OutlinedButton.icon(
            onPressed: _busy ? null : _pasteAndPair,
            icon: const Icon(Icons.content_paste_go_rounded, size: 17),
            label: Text(t('Paste & Link', 'পেস্ট করে লিংক')),
          ),
        if (key != null)
          OutlinedButton.icon(
            onPressed: () => setState(() => _showBackupCode = !_showBackupCode),
            icon: const Icon(Icons.key_rounded, size: 17),
            label: Text(_showBackupCode ? t('Hide Code', 'কোড লুকান') : t('Backup / Pair Code', 'ব্যাকআপ / পেয়ার কোড')),
          ),
        if (paired)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFF87171)),
            onPressed: _unlink,
            icon: const Icon(Icons.link_off_rounded, size: 17),
            label: Text(t('Unlink device', 'আনলিংক করুন')),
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
                Text(t('Your private Pair / Backup Code:', 'আপনার প্রাইভেট পেয়ার / ব্যাকআপ কোড:'), style: const TextStyle(color: Colors.white54, fontSize: 11.5)),
                const SizedBox(height: 4),
                SelectableText(SyncEngine.formatCode(key), style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 13.5, letterSpacing: 1)),
              ]),
            ),
            IconButton(
              tooltip: t('Copy code', 'কোড কপি'),
              icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: SyncEngine.formatCode(key)));
                toast(context, t('Pair code copied ✓', 'পেয়ার কোড কপি হয়েছে ✓'));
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
              decoration: InputDecoration(
                hintText: 'JNL-XXXX-XXXX-…',
                filled: true,
                fillColor: AppTheme.surface900,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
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

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final _codeCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _redeeming = false;

  @override
  void initState() {
    super.initState();
    unawaited(SyncEngine.fetchSupportInfo());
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
      listenable: Listenable.merge([AppState.lang, AppTheme.current, SyncEngine.supporter, SyncEngine.supportInfo]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width >= 760;
        final isSup = SyncEngine.supporter.value;
        final info = SyncEngine.supportInfo.value;
        final accent = AppTheme.accent;

        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(
            backgroundColor: AppTheme.surfaceBg,
            surfaceTintColor: Colors.transparent,
            title: Row(children: [
              Text(t('Support Janala & Themes', 'জানালা সাপোর্ট ও থিম')),
              const SizedBox(width: 10),
              const SupporterBadge(compact: true),
            ]),
          ),
          body: ListView(
            padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: 16),
            children: [
              // Intro banner
              Container(
                padding: const EdgeInsets.all(18),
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
                            ? t('Thank you for supporting Janala! ✨', 'জানালাকে সাপোর্ট করার জন্য অসংখ্য ধন্যবাদ! ✨')
                            : t('100% Free & Ad-Free Forever', 'সবসময় ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Text(
                    t(
                      (info?.noteEn.isNotEmpty ?? false)
                          ? info!.noteEn
                          : 'All movies, Live TV & Cross-Device Sync are 100% free. Voluntary supporters help cover server & domain costs and unlock the Supporter Badge + 5 extra themes across every linked device.',
                      (info?.noteBn.isNotEmpty ?? false)
                          ? info!.noteBn
                          : 'সব মুভি, লাইভ টিভি ও ক্রস-ডিভাইস সিংক ১০০% ফ্রি। স্বেচ্ছায় সাপোর্ট করলে সার্ভার ও ডোমেইন খরচ চালানো সহজ হয়, আর আপনার সব লিংকড ডিভাইসে Supporter ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়।',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 13.5, height: 1.5),
                  ),
                ]),
              ),
              const SizedBox(height: 20),

              // 6 Themes Grid
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(t('APP THEMES', 'অ্যাপ থিম'), style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6)),
                Text(isSup ? t('All 6 unlocked ✨', 'সব ৬টি আনলকড ✨') : t('1 Free · 5 Supporter', '১টি ফ্রি · ৫টি সাপোর্টার'),
                    style: const TextStyle(color: Colors.white54, fontSize: 12)),
              ]),
              const SizedBox(height: 10),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: kJanalaThemes.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 3 : 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: wide ? 2.5 : 2.1,
                ),
                itemBuilder: (_, i) {
                  final th = kJanalaThemes[i];
                  final active = AppTheme.current.value == th.id;
                  final locked = !th.free && !isSup;
                  return InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      if (locked) {
                        toast(context, t('Redeem a Supporter code below to unlock extra themes ❤️', 'এক্সট্রা থিম আনলক করতে নিচে Supporter কোড দিন ❤️'));
                        return;
                      }
                      AppTheme.setTheme(th.id);
                      toast(context, t('Theme applied: ${th.nameEn}', 'থিম চালু হয়েছে: ${th.nameBn}'));
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.surface800,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: active ? th.accent : Colors.white12, width: active ? 2 : 1),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Row(children: [
                            Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: th.accent, border: Border.all(color: Colors.white30))),
                            const SizedBox(width: 6),
                            Container(width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: th.bg, border: Border.all(color: Colors.white24))),
                          ]),
                          Icon(
                            active ? Icons.check_circle_rounded : (locked ? Icons.lock_rounded : Icons.circle_outlined),
                            size: 16,
                            color: active ? th.accent : (locked ? amber : Colors.white38),
                          ),
                        ]),
                        Text(t(th.nameEn, th.nameBn), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5), overflow: TextOverflow.ellipsis),
                      ]),
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),

              // Dynamic Support Payment Options (configured in Admin — never hardcoded in public repo!)
              if (info != null && (info.bkash.isNotEmpty || info.nagad.isNotEmpty || info.bmac.isNotEmpty || info.hasQr)) ...[
                Text(t('HOW TO SUPPORT', 'যেভাবে সাপোর্ট করবেন'), style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.6)),
                const SizedBox(height: 10),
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
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () => openUrl(info.telegram.isNotEmpty ? info.telegram : telegram),
                  icon: const Icon(Icons.send_rounded, size: 16, color: Color(0xFF38BDF8)),
                  label: Text(
                    t('Send last 4 digits / TrxID on Telegram to receive your Supporter code', 'সাপোর্ট করে শেষ ৪ ডিজিট / TrxID Telegram-এ জানালেই Supporter কোড পাবেন'),
                    style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12.5),
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // Redeem Supporter Code
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppTheme.surface800, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('Have a Supporter Code?', 'Supporter কোড আছে?'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 4),
                  Text(
                    t('Redeem once to unlock Badge & 5 extra themes on all your linked devices.', 'একবার কোড দিলেই আপনার সব পেয়ার্ড ডিভাইসে ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হবে।'),
                    style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      hintText: 'SUP-XXXX-XXXX',
                      filled: true,
                      fillColor: AppTheme.surface900,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
                    ),
                    style: const TextStyle(fontFamily: 'monospace', letterSpacing: 1.5),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(
                      hintText: t('Your name for Supporters Wall (optional)', 'Supporters Wall-এ দেখানোর নাম (ঐচ্ছিক)'),
                      filled: true,
                      fillColor: AppTheme.surface900,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white),
                    onPressed: _redeeming ? null : _redeem,
                    child: _redeeming
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(t('Unlock Supporter Perks', 'সাপোর্টার আনলক করুন')),
                  ),
                ]),
              ),

              if (info != null && info.supporters.isNotEmpty) ...[
                const SizedBox(height: 22),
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
              const SizedBox(height: 28),
            ],
          ),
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
