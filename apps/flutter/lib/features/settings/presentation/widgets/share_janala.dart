import 'dart:io' show Platform;

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../engine/site_link.dart';
import '../../../../ui/app.dart';

/// One-tap viral share sheet for Janala Next (WhatsApp, Telegram, Facebook, Copy Link, and native Android share sheet).
class ShareJanala {
  /// janalabd.cv, or Cloudflare's workers.dev address if the domain ever stops answering (see SiteLink)
  static String get downloadUrl => SiteLink.url;

  static String shareMessage() => t(
        '🎬 Janala — Free & ad-free BDIX movies, series & Live TV for Android, PC, Samsung/LG TV & iPhone!\nDownload: $downloadUrl',
        '🎬 জানালা (Janala) — বাংলাদেশের সব BDIX মুভি, সিরিজ আর লাইভ টিভি একদম ফ্রি ও বিজ্ঞাপনমুক্ত! (মোবাইল, পিসি, টিভি ও iPhone)\nডাউনলোড লিংক: $downloadUrl',
      );

  static Future<void> _nativeAndroidShare(String text) async {
    try {
      final intent = AndroidIntent(
        action: 'android.intent.action.SEND',
        type: 'text/plain',
        arguments: <String, dynamic>{
          'android.intent.extra.SUBJECT': 'Janala — Free BDIX Movies & Live TV',
          'android.intent.extra.TEXT': text,
        },
      );
      await intent.launchChooser(t('Share Janala via', 'জানালা শেয়ার করুন'));
    } catch (_) {}
  }

  static Future<void> show(BuildContext context) async {
    final text = shareMessage();
    final encodedText = Uri.encodeComponent(text);
    final encodedUrl = Uri.encodeComponent(downloadUrl);
    final isAndroidMobile = !kIsWeb && Platform.isAndroid && !AppState.tv;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surface900,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.share_rounded, color: AppTheme.accent, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        t('Share Janala with Friends', 'বন্ধুদের সাথে জানালা শেয়ার করুন'),
                        style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  t(
                    'Love Janala? Share it on WhatsApp, Telegram, or Facebook so everyone can enjoy free ad-free BDIX streaming ❤️',
                    'জানালা ভালো লাগলে WhatsApp, Telegram বা Facebook-এ শেয়ার করে বন্ধুদেরও জানান ❤️',
                  ),
                  style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.45),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Text(text, style: const TextStyle(fontSize: 12, color: Colors.white70, height: 1.45)),
                ),
                const SizedBox(height: 14),
                if (isAndroidMobile) ...[
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _nativeAndroidShare(text);
                      },
                      icon: const Icon(Icons.send_rounded, size: 17),
                      label: Text(
                        t('Share via WhatsApp / Apps', 'WhatsApp বা অন্যান্য অ্যাপে শেয়ার করুন'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF4ADE80),
                          side: BorderSide(color: const Color(0xFF25D366).withValues(alpha: 0.5)),
                          backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.14),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          openUrl('https://wa.me/?text=$encodedText');
                        },
                        child: const Text('💬 WhatsApp', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF38BDF8),
                          side: BorderSide(color: const Color(0xFF38BDF8).withValues(alpha: 0.5)),
                          backgroundColor: const Color(0xFF229ED9).withValues(alpha: 0.14),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          openUrl(
                            'https://t.me/share/url?url=$encodedUrl&text=${Uri.encodeComponent(t('🎬 Janala — Free & ad-free BDIX movies & Live TV!', '🎬 জানালা — সব BDIX মুভি, সিরিজ ও লাইভ টিভি একদম ফ্রি!'))}',
                          );
                        },
                        child: const Text('✈️ Telegram', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF60A5FA),
                          side: BorderSide(color: const Color(0xFF1877F2).withValues(alpha: 0.5)),
                          backgroundColor: const Color(0xFF1877F2).withValues(alpha: 0.14),
                        ),
                        onPressed: () {
                          Navigator.of(ctx).pop();
                          openUrl('https://www.facebook.com/sharer/sharer.php?u=$encodedUrl');
                        },
                        child: const Text('📘 Facebook', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: text));
                          Navigator.of(ctx).pop();
                          toast(context, t('Share link copied ✓', 'শেয়ার লিংক কপি হয়েছে ✓'));
                        },
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: Text(t('Copy Link', 'লিংক কপি'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
