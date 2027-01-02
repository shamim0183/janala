/// Settings: language, which player, servers on this internet (check again / turn off), Telegram.
library;

import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Title;

import '../../../../core/types.dart';
import '../../../../engine/bg_music.dart';
import '../../../../engine/engine.dart';
import '../../../../engine/problems.dart';
import '../../../../engine/sync.dart';
import '../../../../engine/wifi_hub.dart';
import '../../../../ui/app.dart';
import '../../../sync/presentation/widgets/backup_tile.dart';
import '../../../sync/presentation/widgets/sync_widgets.dart';
import '../widgets/share_janala.dart';
import '../../../../ui/whats_new.dart';
import 'customize_screen.dart';
import 'lang_prefs_screen.dart';
import '../../../local/data/local_videos.dart';
import '../../../playback/data/external_players.dart';
import '../../../local/presentation/screens/local_videos_screen.dart';
import '../../../wifi_hub/presentation/widgets/wifi_hub_card.dart';

const telegram = 'https://t.me/+81JRX2cBNJFhNWM1';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([AppState.lang, AppState.tvQuality, AppTheme.current, BgMusic.enabled, BgMusic.level, SyncEngine.paired, SyncEngine.supporter, WifiHub.running, Engine.servers, Engine.status, Engine.isp]),
      builder: (context, _) {
        final sv = Engine.servers.value.where((x) => x.enabled).toList();
        final ok = sv.where((x) => x.reachable == true).toList()..sort((a, b) => (a.latencyMs ?? 9999).compareTo(b.latencyMs ?? 9999));
        final busy = Engine.status.value.busy;
        return Scaffold(
          backgroundColor: AppTheme.surfaceBg,
          appBar: AppBar(backgroundColor: AppTheme.surfaceBg, surfaceTintColor: Colors.transparent, automaticallyImplyLeading: false, title: Text(t('Settings', 'সেটিংস'))),
          body: ListView(children: [
            _Head(t('Sync, Wi-Fi Hub & Personalize', 'সিংক, Wi-Fi শেয়ার ও থিম')),
            ListTile(
              leading: Icon(Icons.qr_code_scanner_rounded, color: SyncEngine.paired.value ? bdGreen : AppTheme.accent),
              title: Text(t('Link Devices (QR Sync)', 'ডিভাইস লিংক (QR সিংক)')),
              subtitle: Text(
                SyncEngine.paired.value
                    ? t('Auto-syncing Continue Watching & Watchlist across your devices', 'আপনার সব ডিভাইসে Continue Watching ও Watchlist অটো-সিংক হচ্ছে')
                    : t('Pair PC, Phone, Tablet or TV with 1-second QR — no login needed', 'কোনো লগইন ছাড়াই QR দিয়ে PC, ফোন, ট্যাবলেট বা TV লিংক করুন'),
                style: const TextStyle(color: Colors.white60),
              ),
              trailing: const Row(mainAxisSize: MainAxisSize.min, children: [SyncStatusPill(), SizedBox(width: 4), Icon(Icons.chevron_right_rounded, color: Colors.white38)]),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LinkDevicesPage())),
            ),
            if (!Engine.tv) const BackupTile(), // TVs have no files to pick
            if (WifiHub.supported)
              ListTile(
                leading: Icon(Icons.wifi_tethering_rounded, color: WifiHub.running.value ? bdGreen : amber),
                title: Text(t('Share on Wi-Fi (iPhone / Browser)', 'Wi-Fi শেয়ার (iPhone / ব্রাউজার)')),
                subtitle: Text(
                  WifiHub.running.value
                      ? t('Live at ${WifiHub.url.value} — scan QR on iPhone', 'চালু আছে: ${WifiHub.url.value} — iPhone দিয়ে QR স্ক্যান করুন')
                      : t('Watch BDIX movies & Live TV on iPhone/iPad without PC or Mac', 'PC বা Mac ছাড়াই একই Wi-Fi-তে iPhone/iPad-এ Janala চালান'),
                  style: TextStyle(color: WifiHub.running.value ? bdGreen : Colors.white60),
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (WifiHub.running.value)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: bdGreen.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99), border: Border.all(color: bdGreen.withValues(alpha: 0.4))),
                      child: const Text('ON', style: TextStyle(color: bdGreen, fontSize: 11, fontWeight: FontWeight.w800)),
                    ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                ]),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WifiHubPage())),
              ),
            ListTile(
              leading: const Icon(Icons.favorite_rounded, color: amber),
              title: Row(children: [
                Text(t('Support Janala & Themes', 'জানালা সাপোর্ট ও থিম')),
                const SizedBox(width: 8),
                const SupporterBadge(compact: true),
              ]),
              subtitle: Text(
                SyncEngine.supporter.value
                    ? t('Switch between 6 themes & view Supporters Wall', '৬টি থিম বদলান ও Supporters Wall দেখুন')
                    : t('100% free forever · Voluntary support unlocks Badge & 5 extra themes', 'সবসময় ফ্রি · স্বেচ্ছায় সাপোর্ট করলে ব্যাজ ও ৫টি এক্সট্রা থিম আনলক হয়'),
                style: const TextStyle(color: Colors.white60),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage())),
            ),
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: Icon(AppState.introSound ? Icons.music_note_rounded : Icons.music_off_rounded, color: AppState.introSound ? amber : Colors.white54),
                title: Text(t('Intro sound', 'শুরুর সাউন্ড')),
                subtitle: Text(t('The window-opening sound when the app starts', 'অ্যাপ খোলার সময় জানালা খোলার শব্দ'), style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: AppState.introSound,
                onChanged: (v) => set(() => AppState.introSound = v),
              ),
            ),
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: const Icon(Icons.insights_rounded, color: Colors.white54),
                title: Text(t('Anonymous statistics', 'নাম-পরিচয়হীন পরিসংখ্যান')),
                subtitle: Text(t('Device model — only ever used as totals (privacy policy: janalabd.cv/privacy.html)', 'ডিভাইস মডেল — শুধু মোট হিসাবে (গোপনীয়তা নীতি: janalabd.cv/privacy.html)'), style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: Engine.prefs.getBool('share-stats') != false,
                onChanged: (v) => set(() => Engine.prefs.setBool('share-stats', v)),
              ),
            ),
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: const Icon(Icons.bug_report_rounded, color: Colors.white54),
                title: Text(t('Automatic problem reports', 'সমস্যা হলে নিজে নিজে জানানো')),
                subtitle: Text(
                  t('When the app crashes, stays black, or a video or button doesn’t work, a small report goes out (what happened, device model, the last few steps) so it can be fixed. Never film names, searches, links or passwords.',
                      'অ্যাপ ক্র্যাশ, কালো স্ক্রিন, ভিডিও বা বোতাম কাজ না করলে ছোট একটা রিপোর্ট যায় (কী হয়েছে, ডিভাইস মডেল, শেষ কয়েকটা ধাপ), যাতে ঠিক করা যায়। মুভির নাম, সার্চ, লিংক বা পাসওয়ার্ড কখনো না।'),
                  style: const TextStyle(color: Colors.white60),
                ),
                activeThumbColor: bdGreen,
                value: Problems.enabled,
                onChanged: (v) => set(() => Problems.setEnabled(v)),
              ),
            ),
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: const Icon(Icons.share_rounded, color: Colors.white54),
                title: Text(t('Share servers I add with everyone', 'আমার যোগ করা সার্ভার সবার সাথে শেয়ার করুন')),
                subtitle: Text(t('Only the server address, never passwords. IPTV lists: you are asked first.', 'শুধু সার্ভারের ঠিকানা যায়, পাসওয়ার্ড কখনো না। IPTV লিস্ট হলে আগে জিজ্ঞেস করা হয়।'), style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: Engine.shareServers,
                onChanged: (v) => set(() => Engine.shareServers = v),
              ),
            ),
            SwitchListTile(
              secondary: Icon(BgMusic.enabled.value ? Icons.volume_up_rounded : Icons.volume_off_rounded, color: BgMusic.enabled.value ? amber : Colors.white54),
              title: Text(t('Background Theme Music', 'ব্যাকগ্রাউন্ড থিম মিউজিক')),
              subtitle: Text(
                t(
                  'Play soft jazz piano music while browsing (auto-pauses during movies & Live TV)',
                  'অ্যাপ ব্রাউজ করার সময় হালকা জ্যাজ পিয়ানো মিউজিক বাজবে (মুভি বা লাইভ টিভি চালালে অটো থেমে যাবে)',
                ),
                style: const TextStyle(color: Colors.white60),
              ),
              activeThumbColor: bdGreen,
              value: BgMusic.enabled.value,
              onChanged: BgMusic.setEnabled,
            ),
            if (BgMusic.enabled.value)
              _Choice(
                options: [
                  ('low', t('Low', 'হালকা')),
                  ('med', t('Medium', 'মাঝারি')),
                  ('high', t('High', 'বেশি')),
                ],
                value: BgMusic.level.value,
                onPick: BgMusic.setLevel,
              ),
            // #16: audio / subtitle language order and blocked languages
            ListTile(
              leading: const Icon(Icons.translate_rounded, color: amber),
              title: Text(t('Audio & subtitle languages', 'অডিও ও সাবটাইটেলের ভাষা')),
              subtitle: Text(t('Your order (e.g. English > Japanese > Bangla) and languages to block', 'পছন্দের ক্রম (যেমন English > Japanese > বাংলা) আর যে ভাষা ব্লক করবেন'),
                  style: const TextStyle(color: Colors.white60)),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
              onTap: () => LangPrefsScreen.open(context),
            ),
            if (LocalVideos.canPick)
              ListTile(
                leading: const Icon(Icons.video_file_rounded, color: amber),
                title: Text(t('My videos (files on this device)', 'আমার ভিডিও (এই ডিভাইসের ফাইল)')),
                subtitle: Text(t('Play a movie you downloaded anywhere, with your own subtitles', 'যেখান থেকেই নামানো সিনেমা চালান, নিজের সাবটাইটেলসহ'),
                    style: const TextStyle(color: Colors.white60)),
                trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                onTap: () => LocalVideosScreen.open(context),
              ),
            ListTile(
              leading: const Icon(Icons.tune_rounded, color: amber),
              title: Text(t('Customize Home & Live TV', 'হোম ও লাইভ টিভি সাজান')),
              subtitle: Text(t('Choose Home rows, sports and Live TV categories', 'হোম-এর সারি, খেলা আর লাইভ টিভির ক্যাটাগরি বেছে নিন'), style: const TextStyle(color: Colors.white60)),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomizePage())),
            ),
            _Head(t('Language', 'ভাষা')),
            _Choice(options: const [('en', 'English'), ('bn', 'বাংলা')], value: AppState.lang.value, onPick: AppState.setLang),
            if (isAndroidApp) _Head(t('Player', 'প্লেয়ার')),
            if (isAndroidApp)
              StatefulBuilder(
              builder: (context, set) => _Choice(
                options: [('app', t('Janala (built in)', 'জানালা (নিজস্ব)')), ('mx', 'MX Player'), ('vlc', 'VLC')],
                value: AppState.player,
                onPick: (v) => set(() => AppState.player = v),
              ),
            ),
            // also under the player's Audio button, which live TV shows only when a channel has a choice of audio
            if (isAndroidApp)
              StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                title: Text(t('Compatibility mode', 'কম্প্যাটিবিলিটি মোড')),
                subtitle: Text(t('Turn on if the picture breaks up, flickers or shows coloured blocks', 'ছবি ভেঙে গেলে, ঝিরঝির করলে বা রঙিন ব্লক দেখালে চালু করুন'),
                    style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: AppState.decoder == 'compat',
                onChanged: (v) => set(() => AppState.decoder = v ? 'compat' : 'auto'),
              ),
            ),
            if (ExternalPlayers.supported) _Head(t('Player', 'প্লেয়ার')),
            if (ExternalPlayers.supported) const _PcPlayerPicker(),
            _Head(t('Default speed', 'ডিফল্ট স্পিড')),
            StatefulBuilder(
              builder: (context, set) => _Choice(
                options: [for (final s in AppState.speeds) ('$s', '${s == s.roundToDouble() ? s.round() : s}×')],
                value: '${AppState.defaultSpeed}',
                onPick: (v) => set(() => AppState.defaultSpeed = double.parse(v)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                t('Every movie and episode starts at this speed (in Janala’s own player; not Live TV). Change it any time with the Speed button.',
                    'প্রতিটা মুভি আর পর্ব এই স্পিডে শুরু হবে (জানালার নিজস্ব প্লেয়ারে; লাইভ টিভিতে নয়)। চলার সময় Speed বোতামে বদলানো যায়।'),
                style: const TextStyle(color: Colors.white60, fontSize: 13),
              ),
            ),
            if (isAndroidApp && !Engine.tv) ...[
              _Head(t('Default player brightness', 'প্লেয়ারের ডিফল্ট ব্রাইটনেস')),
              StatefulBuilder(
                builder: (context, set) => _Choice(
                  options: [('system', t('System', 'সিস্টেম')), ('max', t('100%', '১০০%'))],
                  value: AppState.defaultBrightness,
                  onPick: (v) => set(() => AppState.defaultBrightness = v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  t('Remembers brightness separately for each movie/series. Used when a title has no saved brightness yet.',
                      'প্রতিটা মুভি বা সিরিজের ব্রাইটনেস আলাদা করে মনে রাখে। আগে সেট না করা থাকলে এখান থেকে শুরু হবে।'),
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ),
            ],
            StatefulBuilder(
              builder: (context, set) => SwitchListTile(
                secondary: Icon(Icons.videocam_off_outlined, color: Engine.hideCam ? amber : Colors.white54),
                title: Text(t('Hide CAM prints', 'CAM print লুকান')),
                subtitle: Text(
                    t('Leaves out copies filmed in a cinema. A movie that only has a CAM copy stays hidden until a better one arrives.',
                        'হলে ক্যামেরায় তোলা কপি দেখাবে না। যে মুভির শুধু CAM আছে, ভালো কপি না আসা পর্যন্ত সেটাও লুকানো থাকবে।'),
                    style: const TextStyle(color: Colors.white60)),
                activeThumbColor: bdGreen,
                value: Engine.hideCam,
                onChanged: (v) => set(() => Engine.hideCam = v),
              ),
            ),
            if (isAndroidApp)
              StatefulBuilder(
                builder: (context, set) => SwitchListTile(
                  secondary: Icon(Icons.healing_rounded, color: AppState.decoder == 'compat' ? amber : Colors.white54),
                  title: Text(t('Compatibility mode (built-in player)', 'কম্প্যাটিবিলিটি মোড (নিজস্ব প্লেয়ার)')),
                  subtitle: Text(
                      t('Turn on if videos or Live TV show a broken, flickering or blocky picture on this TV',
                          'এই টিভিতে ভিডিও বা লাইভ টিভির ছবি ভেঙে গেলে, ঝিরঝির করলে বা ব্লক দেখালে চালু করুন'),
                      style: const TextStyle(color: Colors.white60)),
                  activeThumbColor: bdGreen,
                  value: AppState.decoder == 'compat',
                  onChanged: (v) => set(() => AppState.decoder = v ? 'compat' : 'auto'),
                ),
              ),
            if (Engine.tv) _Head(t('Default Video Quality (Android TV)', 'ডিফল্ট ভিডিও কোয়ালিটি (Android TV)')),
            if (Engine.tv)
              _Choice(
                options: [
                  ('1080p', t('1080p (Recommended)', '1080p (টিভি স্মুথ)')),
                  ('4k', t('4K / Best', '4K / সেরা')),
                  ('720p', t('720p (Lightest)', '720p (সবচেয়ে হালকা)')),
                ],
                value: AppState.tvQuality.value,
                onPick: AppState.setTvQuality,
              ),
            _Head(t('Servers on this internet', 'এই ইন্টারনেটের সার্ভার')),
            ListTile(
              leading: const Icon(Icons.router_outlined),
              title: Text(Engine.isp.value ?? t('Your internet', 'আপনার ইন্টারনেট')),
              subtitle: Text(t('${ok.length} of ${sv.length} servers work here', '${bnNum(sv.length)}টার মধ্যে ${bnNum(ok.length)}টা সার্ভার এখানে চলে'), style: const TextStyle(color: Colors.white60)),
              trailing: busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: bdGreen))
                  : TextButton(onPressed: () => Engine.start(force: true), child: Text(t('Check again', 'আবার চেক'))),
            ),
            // a short list first; the rest with "see all"
            _ServerList(ok),
            // a server the list doesn't have yet: an IP, a web address or an IPTV (m3u) link
            ListTile(
              leading: const Icon(Icons.add_circle_outline_rounded, color: bdGreen),
              title: Text(t('Add a server', 'সার্ভার যোগ করুন')),
              subtitle: Text(t('An IP, a web address or an IPTV (m3u) link', 'IP, ওয়েব ঠিকানা বা IPTV (m3u) লিংক'), style: const TextStyle(color: Colors.white60)),
              onTap: () => showDialog<void>(context: context, builder: (_) => const _AddServer()),
            ),
            _Head(t('Help', 'সাহায্য')),
            ListTile(
              leading: const Icon(Icons.share_rounded, color: Color(0xFF4ADE80)),
              title: Text(t('Share Janala with Friends', 'বন্ধুদের সাথে জানালা শেয়ার করুন')),
              subtitle: Text(t('WhatsApp, Telegram, Facebook or Copy Link', 'WhatsApp, Telegram, Facebook বা লিংক কপি করুন')),
              onTap: () => ShareJanala.show(context),
            ),
            ListTile(
              leading: const Icon(Icons.send_rounded, color: Color(0xFF38BDF8)),
              title: Text(t('Problem? Tell us on Telegram', 'কোনো সমস্যা? Telegram গ্রুপে জানান')),
              subtitle: const Text('t.me/+81JRX2cBNJFhNWM1', style: TextStyle(color: Color(0xFF38BDF8))),
              onTap: () => openUrl(telegram),
            ),
            // the version, and whether it's the newest: tap for "what's new" — or the update if one is out
            FutureBuilder<(int, String)?>(
              future: WhatsNew.newest(),
              builder: (context, snap) {
                final n = snap.data;
                final behind = n != null && kBuild > 0 && n.$1 > kBuild;
                return ListTile(
                  leading: Icon(behind ? Icons.system_update_rounded : Icons.auto_awesome_rounded, color: behind ? brand : amber),
                  title: Text(t('Janala Next $kVersion${kBuild > 0 ? ' (build $kBuild)' : ''}', 'জানালা Next $kVersion${kBuild > 0 ? ' (বিল্ড ${bnNum(kBuild)})' : ''}')),
                  subtitle: Text(
                    behind
                        ? t('New version ${n.$2} is out — tap to update', 'নতুন ভার্সন ${n.$2} এসেছে — আপডেট করতে চাপুন')
                        : n != null && kBuild > 0
                            ? t("✓ Newest version — tap to see what's new", '✓ সর্বশেষ ভার্সন — নতুন কী এসেছে দেখতে চাপুন')
                            : t("What's new in this update — tap to see", 'এই আপডেটে নতুন কী এসেছে — দেখতে চাপুন'),
                    style: TextStyle(color: behind ? brand : (n != null ? bdGreen : Colors.white60), fontWeight: behind ? FontWeight.w600 : null),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
                  onTap: () => behind ? WhatsNew.checkNow(context) : WhatsNew.show(context),
                );
              },
            ),
            // a version skipped with "Later" can be had here any time
            ListTile(
              leading: const Icon(Icons.system_update_rounded, color: brand),
              title: Text(t('Check for updates', 'আপডেট আছে কিনা দেখুন')),
              subtitle: Text(t('Shows the download if a newer version is out', 'নতুন ভার্সন থাকলে ডাউনলোড দেখাবে'), style: const TextStyle(color: Colors.white60)),
              onTap: () => WhatsNew.checkNow(context),
            ),
            // the owner switches a device on with this code (Insights → admin): it then also gets the
            // IPTV playlists still waiting for his OK
            if ((Engine.prefs.getString('dev-id') ?? '').length >= 6)
              ListTile(
                leading: const Icon(Icons.qr_code_2_rounded, color: Colors.white54),
                title: Text(t('Device code', 'ডিভাইস কোড')),
                subtitle: SelectableText(Engine.prefs.getString('dev-id')!.substring(0, 6),
                    style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, letterSpacing: 3, color: Colors.white)),
              ),
            const SizedBox(height: 24),
          ]),
        );
      },
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.fromLTRB(16, 22, 16, 6), child: Text(text, style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.5)));
}

/// PC: Janala's own player, or a player installed on this computer (found by itself), or any program picked here.
class _PcPlayerPicker extends StatefulWidget {
  const _PcPlayerPicker();
  @override
  State<_PcPlayerPicker> createState() => _PcPlayerPickerState();
}

class _PcPlayerPickerState extends State<_PcPlayerPicker> {
  List<ExternalPlayer> found = const [];
  bool looking = true;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look({bool again = false}) async {
    setState(() => looking = true);
    final l = await ExternalPlayers.installed(refresh: again);
    if (mounted) setState(() {
      found = l;
      looking = false;
    });
  }

  Future<void> _pickProgram() async {
    try {
      final f = await FilePicker.pickFile(
        dialogTitle: t('Choose the player program', 'প্লেয়ারের প্রোগ্রামটা বেছে নিন'),
        type: Platform.isWindows ? FileType.custom : FileType.any,
        allowedExtensions: Platform.isWindows ? const ['exe'] : null,
      );
      final path = f?.path;
      if (path == null || path.isEmpty) return;
      ExternalPlayers.customPath = path;
      ExternalPlayers.choice = 'custom';
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) toast(context, t('Could not open the file chooser', 'ফাইল বাছার জানালা খোলা গেল না'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final custom = ExternalPlayers.customPath;
    final customName = custom?.split(RegExp(r'[\\/]')).last;
    final options = <(String, String)>[
      ('app', t('Janala (built in)', 'জানালা (নিজস্ব)')),
      for (final p in found) (p.id, p.name),
      if (custom != null) ('custom', customName ?? t('My player', 'আমার প্লেয়ার')),
    ];
    final choice = ExternalPlayers.choice;
    // a choice whose player was removed shows as Janala (playing falls back to Janala and says so)
    final shown = options.any((o) => o.$1 == choice) ? choice : 'app';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _Choice(options: options, value: shown, onPick: (v) => setState(() => ExternalPlayers.choice = v)),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        child: Text(
          looking
              ? t('Looking for players on this computer…', 'এই কম্পিউটারে প্লেয়ার খোঁজা হচ্ছে…')
              : found.isEmpty
                  ? t('No other player found (VLC, PotPlayer, MPC-HC, mpv …). Install one, or choose its program below.',
                      'অন্য কোনো প্লেয়ার পাওয়া যায়নি (VLC, PotPlayer, MPC-HC, mpv …)। একটা ইনস্টল করুন, বা নিচে থেকে প্রোগ্রামটা বেছে দিন।')
                  : t('Movies, episodes and Live TV open in the player you pick. Continue watching keeps your place only in Janala’s own player.',
                      'মুভি, পর্ব আর লাইভ টিভি আপনার বাছা প্লেয়ারে খুলবে। কোথায় থেমেছিলেন সেটা শুধু জানালার নিজস্ব প্লেয়ারে মনে থাকে।'),
          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 2, 16, 4),
        child: Wrap(spacing: 4, children: [
          TextButton.icon(
            onPressed: _pickProgram,
            icon: const Icon(Icons.folder_open_rounded, size: 18),
            label: Text(t('Choose another player…', 'অন্য প্লেয়ার বেছে নিন…')),
          ),
          TextButton.icon(
            onPressed: looking ? null : () => _look(again: true),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(t('Look again', 'আবার খুঁজুন')),
          ),
        ]),
      ),
    ]);
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.options, required this.value, required this.onPick});
  final List<(String, String)> options;
  final String value;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Wrap(spacing: 8, children: [
          for (final (id, label) in options)
            ChoiceChip(
              label: Text(label),
              selected: value == id,
              onSelected: (_) => onPick(id),
              selectedColor: brand,
              labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              backgroundColor: ink700,
              side: BorderSide.none,
              showCheckmark: false,
            ),
        ]),
      );
}

class _ServerList extends StatefulWidget {
  const _ServerList(this.list);
  final List<ServerEntry> list;
  @override
  State<_ServerList> createState() => _ServerListState();
}

class _ServerListState extends State<_ServerList> {
  static const _first = 5;
  bool all = false;
  @override
  Widget build(BuildContext context) {
    final l = widget.list;
    return Column(children: [
      for (final s in all ? l : l.take(_first)) _ServerTile(s),
      if (l.length > _first)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))).copyWith(
                side: WidgetStateProperty.resolveWith((s) => BorderSide(color: s.contains(WidgetState.focused) ? Colors.white : Colors.white24, width: s.contains(WidgetState.focused) ? 3 : 1)),
              ),
              onPressed: () => setState(() => all = !all),
              icon: Icon(all ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              label: Text(all ? t('Show less', 'কম দেখান') : t('See all ${l.length} servers', 'আরও ${bnNum(l.length - _first)}টা সার্ভার দেখুন')),
            ),
          ),
        ),
    ]);
  }
}

class _ServerTile extends StatelessWidget {
  const _ServerTile(this.s);
  final ServerEntry s;
  @override
  Widget build(BuildContext context) {
    final ms = s.latencyMs;
    final color = ms == null ? Colors.white38 : (ms < 300 ? bdGreen : (ms < 900 ? amber : brand));
    return ListTile(
      dense: true,
      leading: Icon(s.isLive ? Icons.live_tv_rounded : Icons.dns_outlined, color: Colors.white54),
      title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(Uri.tryParse(s.url)?.host ?? s.url, style: const TextStyle(color: Colors.white38)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(ms == null ? '' : '$ms ms', style: TextStyle(color: color, fontSize: 12)),
        // favourite servers are starred on a title page now (#16 feedback: Settings stays short)
      ]),
    );
  }
}

class _AddServer extends StatefulWidget {
  const _AddServer();
  @override
  State<_AddServer> createState() => _AddServerState();
}

class _AddServerState extends State<_AddServer> {
  final _c = TextEditingController();
  bool _busy = false;
  bool _testing = false;
  String? _err;
  ServerCheckResult? _check;
  bool _added = false;

  /// a playlist just added: share it with everyone? (no answer = it stays on this device)
  ServerEntry? _ask;

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _err = null;
      _check = null;
      _added = false;
    });
    final res = await Engine.testServerUrl(_c.text, t: t);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _check = res;
      if (!res.ok) _err = res.error;
    });
  }

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _err = null;
      _added = false;
    });
    final check = await Engine.testServerUrl(_c.text, t: t);
    if (!mounted) return;
    if (!check.ok) {
      setState(() {
        _busy = false;
        _check = check;
        _err = check.error;
      });
      return;
    }
    final e = await Engine.addServer(_c.text, t: t, tested: check.server);
    if (!mounted) return;
    if (e == null) {
      setState(() {
        _busy = false;
        _check = check;
        _added = true;
        _ask = Engine.askToShare();
      });
    } else {
      setState(() {
        _busy = false;
        _check = ServerCheckResult(ok: false, statusCode: check.statusCode, latencyMs: check.latencyMs, error: e);
        _err = e;
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _buildResultCard() {
    final r = _check;
    if (r == null) return const SizedBox.shrink();
    final isWarn = r.isSingleStream;
    final accent = r.ok ? bdGreen : (isWarn ? amber : Colors.redAccent);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                r.ok ? Icons.check_circle_rounded : (isWarn ? Icons.warning_amber_rounded : Icons.error_rounded),
                color: accent,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _added
                      ? t('Added & active in your ISP!', 'সফলভাবে যোগ হয়েছে ও আপনার ISP-তে চালু আছে!')
                      : r.ok
                          ? t('Working in your ISP!', 'আপনার ISP থেকে চালু আছে!')
                          : (isWarn ? t('Single stream, not a playlist', 'সিঙ্গেল স্ট্রিম — প্লেলিস্ট না') : r.statusCode >= 200 && r.statusCode < 300
                              ? t('Can’t be added', 'যোগ করা যাচ্ছে না')
                              : t('Not working in your ISP', 'আপনার ISP থেকে কাজ করছে না')),
                  style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
              ),
              if (r.statusCode > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: accent.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'HTTP ${r.statusCode} · ${r.latencyMs} ms',
                    style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                  ),
                ),
            ],
          ),
          if (r.ok && r.channelCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              t('📺 ${r.channelCount} Live TV channels found', '📺 ${bnNum(r.channelCount)}টি লাইভ টিভি চ্যানেল পাওয়া গেছে'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            if (r.sampleChannels.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                r.sampleChannels.join(' · '),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
            ],
          ] else if (!r.ok && r.error != null) ...[
            const SizedBox(height: 6),
            Text(r.error!, style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.4)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: ink900,
        title: Text(t('Add a server / M3U', 'সার্ভার বা M3U যোগ করুন')),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: _c,
                autofocus: true,
                enabled: !_busy && !_testing,
                keyboardType: TextInputType.url,
                onSubmitted: (_) => (_busy || _testing) ? null : _go(),
                decoration: InputDecoration(
                  hintText: 'http://10.16.100.244  ·  ftp.example.net  ·  …/list.m3u',
                  hintStyle: const TextStyle(color: Colors.white38, fontSize: 13),
                  errorText: _check == null ? _err : null,
                  errorMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t(
                  'Checks live HTTP 200 status & channel count from your own ISP before saving.',
                  'সেভ করার আগে আপনার নিজের ISP থেকে HTTP 200 স্ট্যাটাস ও চ্যানেল সংখ্যা যাচাই করে দেখাবে।',
                ),
                style: const TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
              _buildResultCard(),
              if (_ask != null) ...[
                const SizedBox(height: 14),
                Text(t('Share this IPTV list with everyone?', 'এই IPTV লিস্ট সবার সাথে শেয়ার করবেন?'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  t("Don't share a list you paid for or your own private link.", 'কেনা বা নিজের ব্যক্তিগত লিংক হলে শেয়ার করবেন না।'),
                  style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton(autofocus: true, onPressed: () => setState(() => _ask = null), child: Text(t('No, only for me', 'না, শুধু আমার জন্য'))),
                  OutlinedButton(
                    onPressed: () {
                      unawaited(Engine.sharePlaylist(_ask!));
                      setState(() => _ask = null);
                    },
                    child: Text(t('Yes, share', 'হ্যাঁ, শেয়ার করুন')),
                  ),
                ]),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: (_busy || _testing) ? null : () => Navigator.pop(context),
            child: Text(_added ? t('Done', 'সম্পন্ন') : t('Cancel', 'বাতিল')),
          ),
          if (!_added)
            OutlinedButton.icon(
              onPressed: (_busy || _testing) ? null : _test,
              icon: _testing
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.network_check_rounded, size: 16),
              label: Text(t('Test', 'চেক করুন')),
            ),
          if (!_added)
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: brand, foregroundColor: Colors.white),
              onPressed: (_busy || _testing) ? null : _go,
              child: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text(t('Add', 'যোগ করুন')),
            ),
        ],
      );
}
