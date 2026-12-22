/// Settings → Backup file (#148): for when no linked device is left to sync from.
library;

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Title;

import '../../../../engine/backup.dart';
import '../../../../engine/sync.dart';
import '../../../../ui/app.dart';

class BackupTile extends StatelessWidget {
  const BackupTile({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
        leading: const Icon(Icons.save_alt_rounded, color: amber),
        title: Text(t('Backup file', 'ফাইলে ব্যাকআপ')),
        subtitle: Text(
          t('Save history, lists, ♥ channels and settings, or restore them on a new device', 'হিস্ট্রি, তালিকা, ♥ চ্যানেল আর সেটিংস সেভ করুন, বা নতুন ডিভাইসে ফিরিয়ে আনুন'),
          style: const TextStyle(color: Colors.white60),
        ),
        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white38),
        onTap: () => _menu(context),
      );

  Future<void> _menu(BuildContext context) async {
    final save = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t('Backup file', 'ফাইলে ব্যাকআপ')),
        content: Text(t(
          'Even with every device gone, a new one gets your history, Watchlist, favourites, Live TV ♥ channels and settings back from this file, in normal Janala too. Servers you added yourself and your supporter code are not in the file.',
          'সব ডিভাইস হারালেও নতুন ডিভাইসে এই ফাইল থেকে হিস্ট্রি, Watchlist, পছন্দ, লাইভ টিভির ♥ চ্যানেল আর সেটিংস ফিরে পাবেন, সাধারণ Janala-তেও। নিজে যোগ করা সার্ভার আর সাপোর্টার কোড ফাইলে থাকে না।',
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('Restore from file', 'ফাইল থেকে ফিরিয়ে আনুন'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('Save backup', 'ব্যাকআপ সেভ করুন'))),
        ],
      ),
    );
    if (save == null || !context.mounted) return;
    save ? await _save(context) : await _restore(context);
  }

  Future<void> _save(BuildContext context) async {
    try {
      final to = await FilePicker.saveFile(
        fileName: backupName(DateTime.now()),
        bytes: utf8.encode(jsonEncode(SyncEngine.makeBackup())),
        mimeType: 'application/json',
      );
      if ((to == null && !kIsWeb) || !context.mounted) return; // closed without choosing a place
      toast(context, t('Backup file saved ✓ Keep it somewhere safe', 'ব্যাকআপ ফাইল সেভ হয়েছে ✓ ফাইলটা নিরাপদ জায়গায় রাখুন'));
    } catch (_) {
      if (context.mounted) toast(context, t('Could not save the file', 'ফাইলটা সেভ করা গেল না'), ok: false);
    }
  }

  Future<void> _restore(BuildContext context) async {
    Map<String, dynamic>? b;
    try {
      // any type: some Android file pickers grey out .json files
      final f = await FilePicker.pickFile();
      if (f == null) return;
      final n = await f.length();
      if (n != null && n <= kBackupMaxBytes) {
        b = cleanBackup(jsonDecode(utf8.decode(await f.readAsBytes())), DateTime.now().millisecondsSinceEpoch);
      }
    } catch (_) {
      // not JSON
    }
    if (!context.mounted) return;
    if (b == null) return toast(context, t('This is not a Janala backup file', 'এটা জানালার ব্যাকআপ ফাইল নয়'), ok: false);
    final n = backupCounts(b);
    final at = DateTime.fromMillisecondsSinceEpoch(b['at'] as int);
    final day = '${at.day}/${at.month}/${at.year}';
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t('Restore this backup?', 'এই ব্যাকআপ ফিরিয়ে আনবেন?')),
        content: Text(t(
          'Backup of $day: ${n.history} history entries, ${n.lists} listed titles, ${n.live} ♥ channels. They all come back, also the ones you removed since. What you added since stays. Settings change to the ones in the file.',
          '$day তারিখের ব্যাকআপ: ${n.history}টি হিস্ট্রি, ${n.lists}টি তালিকার মুভি-সিরিজ, ${n.live}টি ♥ চ্যানেল। সব ফিরে আসবে, পরে মুছে ফেলাগুলোও। পরে যা যোগ করেছেন তা থাকবে। সেটিংস ফাইলের মতো হয়ে যাবে।',
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('Cancel', 'বাতিল'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('Restore', 'ফিরিয়ে আনুন'))),
        ],
      ),
    );
    if (yes != true) return;
    SyncEngine.restoreBackup(b);
    if (context.mounted) toast(context, t('Backup restored ✓', 'ব্যাকআপ ফিরিয়ে আনা হয়েছে ✓'));
  }
}
