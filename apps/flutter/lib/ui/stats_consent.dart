/// One-time question (Bangladesh PDPO 2025: explicit consent): may Janala send anonymous statistics (device model;
/// watch time by hour where the app counts it) that are only ever used as totals? Until the viewer says yes only the
/// daily random device count is sent (needed to run the service). Same question and meaning as Normal Janala
/// (StatsConsent.tsx); changeable in Settings.
library;

import 'package:flutter/material.dart' hide Title;

import '../engine/engine.dart';
import 'app.dart';

const kPrivacyUrl = 'https://janalabd.cv/privacy.html';
const kShareStatsKey = 'share-stats';

class StatsConsent {
  /// null = not asked yet
  static bool? get value => Engine.prefs.getBool(kShareStatsKey);
  static set value(bool? v) => v == null ? Engine.prefs.remove(kShareStatsKey) : Engine.prefs.setBool(kShareStatsKey, v);

  static Future<void> maybeAsk(BuildContext context) async {
    if (value != null || !context.mounted) return;
    final yes = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text(t('Help make Janala better?', 'জানালাকে আরও ভালো করতে সাহায্য করবেন?')),
        content: SingleChildScrollView(
          child: Text(t(
            'Janala can send anonymous statistics: how long and at what hour videos are watched, and the device model. They are only ever used as totals (e.g. “40 % watch on TV”) to improve Janala and in summary reports for partners. Never your name, phone, IP or which videos you watched. You can change this any time in Settings.',
            'জানালা কিছু নাম-পরিচয়হীন পরিসংখ্যান পাঠাতে পারে: কতক্ষণ আর কোন ঘণ্টায় দেখা হয়, আর ডিভাইসের মডেল। এগুলো শুধু মোট হিসাবে ব্যবহার হয় (যেমন “৪০% TV-তে দেখে”) — জানালা উন্নত করতে আর পার্টনারদের সারাংশ রিপোর্টে। আপনার নাম, ফোন, IP বা কোন ভিডিও দেখেছেন — কখনো না। যেকোনো সময় সেটিংসে বদলাতে পারবেন।',
          )),
        ),
        actions: [
          TextButton(onPressed: () => openUrl(kPrivacyUrl), child: Text(t('Privacy policy', 'গোপনীয়তা নীতি'))),
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('No thanks', 'না, ধন্যবাদ'))),
          FilledButton(autofocus: true, onPressed: () => Navigator.pop(c, true), child: Text(t('Yes, allow', 'হ্যাঁ, দিন'))),
        ],
      ),
    );
    value = yes ?? false;
  }
}
