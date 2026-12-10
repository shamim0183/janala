/// Settings → Share on Wi-Fi (iPhone / iPad / Browser) screen for Janala Next.
library;

import 'package:flutter/material.dart' hide Title;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/app.dart';
import '../../../catalog/presentation/providers/catalog_providers.dart';
import '../../../live_tv/presentation/providers/live_tv_providers.dart';
import '../../../sync/presentation/widgets/qr_widget.dart';
import '../providers/wifi_hub_providers.dart';

class WifiHubPage extends ConsumerStatefulWidget {
  const WifiHubPage({super.key});
  @override
  ConsumerState<WifiHubPage> createState() => _WifiHubPageState();
}

class _WifiHubPageState extends ConsumerState<WifiHubPage> {
  Future<void> _toggle() async {
    final wasRunning = ref.read(wifiHubControllerProvider).running;
    final ok = await ref.read(wifiHubControllerProvider.notifier).toggle();
    if (!mounted) return;
    if (wasRunning) {
      toast(context, t('Wi-Fi Hub stopped', 'Wi-Fi শেয়ার বন্ধ হয়েছে'));
    } else {
      final err = ref.read(wifiHubControllerProvider).error;
      toast(
        context,
        ok
            ? t('Wi-Fi Hub is live! Scan QR from your iPhone camera.', 'Wi-Fi শেয়ার চালু হয়েছে! iPhone ক্যামেরা দিয়ে QR স্ক্যান করুন।')
            : t('Could not start Wi-Fi Hub ($err)', 'Wi-Fi শেয়ার চালু করা যায়নি'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final hub = ref.watch(wifiHubControllerProvider);
    final titles = ref.watch(catalogControllerProvider).titles.length;
    final chans = ref.watch(liveTvControllerProvider).channels.length;
    final _busy = hub.busy;
    return ListenableBuilder(
      listenable: AppState.lang,
      builder: (context, _) {
        final on = hub.running;
        final shareUrl = hub.url;
        final devs = hub.clients;
        final wide = MediaQuery.sizeOf(context).width >= 760;

        return Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: bg,
            surfaceTintColor: Colors.transparent,
            title: Text(t('Share on Wi-Fi (iPhone / Browser)', 'Wi-Fi শেয়ার (iPhone / ব্রাউজার)')),
          ),
          body: ListView(
            padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16, vertical: 16),
            children: [
              // Header card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: ink800,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: on ? bdGreen.withValues(alpha: 0.45) : Colors.white12),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.wifi_tethering_rounded, color: on ? bdGreen : amber, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(
                          t('Watch Janala on iPhone / iPad — No PC or Mac Needed!', 'PC বা Mac ছাড়াই iPhone / iPad-এ Janala চালান!'),
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          t(
                            '$titles movies/series & $chans Live TV channels ready to share on your home Wi-Fi.',
                            '${bnNum(titles)}টি মুভি/সিরিজ ও ${bnNum(chans)}টি লাইভ চ্যানেল আপনার বাসার Wi-Fi-তে শেয়ার করার জন্য প্রস্তুত।',
                          ),
                          style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                        ),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: on ? const Color(0xFFDC2626) : bdGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _busy ? null : _toggle,
                      icon: _busy
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Icon(on ? Icons.stop_circle_outlined : Icons.play_circle_fill_rounded),
                      label: Text(
                        on ? t('Stop Wi-Fi Share', 'Wi-Fi শেয়ার বন্ধ করুন') : t('Start Wi-Fi Share', 'Wi-Fi শেয়ার চালু করুন'),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                  ),
                ]),
              ),

              if (on && shareUrl.isNotEmpty) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: ink800,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(width: 8, height: 8, decoration: const BoxDecoration(shape: BoxShape.circle, color: bdGreen)),
                      const SizedBox(width: 7),
                      Text(
                        devs > 0
                            ? t('Live on Wi-Fi · $devs device(s) connected', 'Wi-Fi-তে চালু আছে · ${bnNum(devs)}টি ডিভাইস কানেক্টেড')
                            : t('Live on Wi-Fi · Waiting for iPhone / browser', 'Wi-Fi-তে চালু আছে · iPhone বা ব্রাউজার থেকে কানেক্ট করুন'),
                        style: const TextStyle(color: bdGreen, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ]),
                    const SizedBox(height: 16),
                    QrCodeView(data: shareUrl, size: AppState.tv ? 210 : 185),
                    const SizedBox(height: 12),
                    Text(
                      t('Point your iPhone / iPad camera at this QR code to open Janala in Safari', 'আপনার iPhone বা iPad-এর ক্যামেরা দিয়ে এই QR স্ক্যান করলেই Safari-তে Janala খুলে যাবে'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(color: ink900, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white12)),
                      child: Row(children: [
                        Expanded(
                          child: SelectableText(
                            shareUrl,
                            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w800, fontSize: 14, color: Colors.white),
                          ),
                        ),
                        IconButton(
                          tooltip: t('Copy address', 'লিংক কপি'),
                          icon: const Icon(Icons.copy_rounded, size: 19),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: shareUrl));
                            toast(context, t('Address copied ✓', 'লিংক কপি হয়েছে ✓'));
                          },
                        ),
                      ]),
                    ),
                  ]),
                ),
              ],

              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: ink900, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('HOW TO USE ON IPHONE / IPAD', 'iPhone / iPad-এ যেভাবে চালাবেন'),
                      style: const TextStyle(color: amber, fontWeight: FontWeight.w800, fontSize: 12.5, letterSpacing: 0.5)),
                  const SizedBox(height: 8),
                  Text(
                    t(
                      '1. Connect this device and your iPhone/iPad to the same Wi-Fi.\n'
                          '2. Tap "Start Wi-Fi Share" above and scan the QR code with your iPhone camera.\n'
                          '3. In Safari, tap Share → "Add to Home Screen" for an app-like experience.\n'
                          '4. MP4 movies & Live TV play directly in Safari. For MKV movies, install the free "VLC for Mobile" app from the App Store and tap "Open in VLC"!',
                      '১. এই ডিভাইস আর আপনার iPhone/iPad একই Wi-Fi-তে কানেক্ট রাখুন।\n'
                          '২. উপরে "Wi-Fi শেয়ার চালু করুন" চেপে iPhone ক্যামেরা দিয়ে QR স্ক্যান করুন।\n'
                          '৩. Safari-তে Share → "Add to Home Screen" দিলে অ্যাপের মতো আইকন হয়ে যাবে।\n'
                          '৪. MP4 মুভি ও লাইভ টিভি সরাসরি Safari-তেই চলবে। MKV মুভির জন্য App Store থেকে ফ্রি "VLC for Mobile" ইনস্টল করে "VLC-তে চালান" চাপুন!',
                    ),
                    style: const TextStyle(color: Colors.white70, fontSize: 13, height: 1.55),
                  ),
                ]),
              ),
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}
