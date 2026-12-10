/// Animated, heartfelt Supporter Thank-You celebration popup (bilingual EN + বাংলা).
/// Shown automatically ONCE per approval cycle as soon as Admin approves a supporter's payment.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart' hide Title;

import '../../../engine/engine.dart';
import '../../../engine/sync.dart';
import '../../../ui/app.dart';
import '../../sync/presentation/widgets/sync_widgets.dart';

class SupporterThankYou {
  static const _prefKey = 'supporter:thanked-cycle';
  static bool _showing = false;

  static Future<void> maybeShow(BuildContext context) async {
    if (_showing || !SyncEngine.isSupporterActive) return;
    final cycle = '${SyncEngine.supporterUntil.value}';
    final seen = Engine.prefs.getString(_prefKey);
    if (seen == cycle) return;
    await Engine.prefs.setString(_prefKey, cycle);
    if (!context.mounted) return;
    await show(context);
  }

  static Future<void> show(BuildContext context) async {
    if (_showing) return;
    _showing = true;
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: 'Close',
        barrierColor: Colors.black.withValues(alpha: 0.78),
        transitionDuration: const Duration(milliseconds: 340),
        pageBuilder: (_, __, ___) => const _SupporterThankYouDialog(),
        transitionBuilder: (_, anim, __, child) {
          final curve = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
          return FadeTransition(
            opacity: anim,
            child: ScaleTransition(scale: Tween<double>(begin: 0.86, end: 1.0).animate(curve), child: child),
          );
        },
      );
    } finally {
      _showing = false;
    }
  }
}

class _SupporterThankYouDialog extends StatefulWidget {
  const _SupporterThankYouDialog();

  @override
  State<_SupporterThankYouDialog> createState() => _SupporterThankYouDialogState();
}

class _SupporterThankYouDialogState extends State<_SupporterThankYouDialog> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (context, _, __) {
        return Dialog(
          backgroundColor: AppTheme.surface900,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: amber.withValues(alpha: 0.55), width: 1.4),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Shimmering celebration gradient bar
                    Container(
                      height: 5,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xFFE2136E), amber, bdGreen]),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Top row: Verified badge + EN|বাংলা toggle + Close (✕) button
                          Row(children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: amber.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: amber.withValues(alpha: 0.45)),
                              ),
                              child: Text(
                                t('✨ SUPPORT RECEIVED', '✨ সাপোর্ট গৃহীত হয়েছে'),
                                style: const TextStyle(color: amber, fontSize: 10.5, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                              ),
                            ),
                            const Spacer(),
                            const PopupLangToggle(),
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints.tightFor(width: 30, height: 30),
                            ),
                          ]),
                          const SizedBox(height: 14),

                          // Animated pulsing heart emblem with floating sparkles
                          AnimatedBuilder(
                            animation: _anim,
                            builder: (_, __) {
                              final tVal = _anim.value * 2 * math.pi;
                              final pulse = 1.0 + 0.07 * math.sin(tVal);
                              final floatY = 4.0 * math.sin(tVal);
                              return SizedBox(
                                height: 96,
                                width: 170,
                                child: Stack(alignment: Alignment.center, children: [
                                  // Soft radial golden-pink aura
                                  Container(
                                    width: 84 * pulse,
                                    height: 84 * pulse,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: RadialGradient(colors: [
                                        const Color(0xFFE2136E).withValues(alpha: 0.35),
                                        amber.withValues(alpha: 0.12),
                                        Colors.transparent,
                                      ]),
                                    ),
                                  ),
                                  // Floating sparkle accents
                                  Positioned(
                                    left: 20,
                                    top: 12 + floatY,
                                    child: Text('✨', style: TextStyle(fontSize: 16, color: amber.withValues(alpha: 0.9))),
                                  ),
                                  Positioned(
                                    right: 18,
                                    top: 18 - floatY,
                                    child: const Text('🎉', style: TextStyle(fontSize: 16)),
                                  ),
                                  Positioned(
                                    right: 26,
                                    bottom: 10 + floatY * 0.7,
                                    child: Text('✨', style: TextStyle(fontSize: 13, color: Colors.pinkAccent.withValues(alpha: 0.9))),
                                  ),
                                  Positioned(
                                    left: 26,
                                    bottom: 12 - floatY * 0.7,
                                    child: const Text('❤️', style: TextStyle(fontSize: 13)),
                                  ),
                                  // Center emblem
                                  Transform.scale(
                                    scale: pulse,
                                    child: Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [Color(0xFFE2136E), amber],
                                        ),
                                        boxShadow: [
                                          BoxShadow(color: const Color(0xFFE2136E).withValues(alpha: 0.45), blurRadius: 20),
                                        ],
                                      ),
                                      child: const Icon(Icons.favorite_rounded, color: Colors.white, size: 32),
                                    ),
                                  ),
                                ]),
                              );
                            },
                          ),
                          const SizedBox(height: 10),

                          // Heartfelt headline
                          Text(
                            t('Thank You, Dear Supporter! ❤️', 'অসংখ্য ধন্যবাদ, প্রিয় সাপোর্টার! ❤️'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.white, height: 1.25),
                          ),
                          const SizedBox(height: 10),

                          // Heartfelt appreciation message
                          Text(
                            t(
                              'People who truly recognize hard work make all the difference. Your generous support and kindness inspire me to keep making Janala faster, better, and 100% free & ad-free for everyone.',
                              'মানুষের পরিশ্রমকে যাঁরা মূল্যায়ন করেন, আপনি তাঁদেরই একজন। আপনার এই আন্তরিক সাপোর্ট ও উদারতা আমাকে জানালাকে আরও ভালো, দ্রুত এবং সবার জন্য ১০০% ফ্রি ও বিজ্ঞাপনমুক্ত রাখতে নতুন অনুপ্রেরণা জোগায়।',
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 13.3, color: Colors.white70, height: 1.55),
                          ),
                          const SizedBox(height: 14),

                          // Instant confirmation & auto-unlock notice
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: bdGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: bdGreen.withValues(alpha: 0.35)),
                            ),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Text('🎁', style: TextStyle(fontSize: 18)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  t(
                                    'Request received! As soon as it is verified, your ✨ Supporter badge & all 5 premium themes will unlock automatically across all your linked devices.',
                                    'আপনার সাপোর্ট রিকোয়েস্ট জমা হয়েছে! ভেরিফাই হওয়া মাত্রই আপনার সব ডিভাইসে ✨ Supporter ব্যাজ ও ৫টি প্রিমিয়াম থিম অটো আনলক হয়ে যাবে।',
                                  ),
                                  style: const TextStyle(color: Color(0xFFA7F3D0), fontSize: 12.2, fontWeight: FontWeight.w600, height: 1.45),
                                ),
                              ),
                            ]),
                          ),
                          const SizedBox(height: 18),

                          // Action buttons
                          Row(children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportPage()));
                                },
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFE2136E),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.palette_rounded, size: 17),
                                label: Text(t('Explore Themes', 'প্রিমিয়াম থিম দেখুন'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white24),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              child: Text(t('Awesome!', 'অসাধারণ!'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
