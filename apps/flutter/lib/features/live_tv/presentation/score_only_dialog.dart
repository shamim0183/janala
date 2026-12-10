/// Clean bilingual (English + Bangla) popup shown when a live match's broadcast
/// channel is not active on the user's ISP Live TV IP (Score-only mode).
library;

import 'package:flutter/material.dart' hide Title;

import '../../../ui/app.dart';
import 'screens/football_screen.dart';
import '../../sync/presentation/widgets/sync_widgets.dart';

Future<void> showScoreOnlyMatchDialog(
  BuildContext context,
  FbMatch match, {
  VoidCallback? onBrowseLiveTv,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => ValueListenableBuilder<String>(
      valueListenable: AppState.lang,
      builder: (_, __, ___) => Dialog(
      backgroundColor: AppTheme.surface900,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Colors.white12),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDC2626).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.45)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(
                      match.state == 'in' ? liveClockLabel(match.clock) : t('LIVE SCORE', 'লাইভ স্কোর'),
                      style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 10.5, fontWeight: FontWeight.w800),
                    ),
                  ]),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${match.code == 'cricket' ? '🏏 ' : '⚽ '}${match.league}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                const PopupLangToggle(),
                const SizedBox(width: 4),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white54),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(width: 28, height: 28),
                ),
              ]),
              const SizedBox(height: 14),
              // Mini Live Scoreboard
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppTheme.surface800,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                ),
                child: Column(children: [
                  Row(children: [
                    teamLogoBadge(match.homeLogo, match.home, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(match.home, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                    Text(
                      match.homeScore.isEmpty ? '—' : match.homeScore,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    teamLogoBadge(match.awayLogo, match.away, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(match.away, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    ),
                    Text(
                      match.awayScore.isEmpty ? '—' : match.awayScore,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()]),
                    ),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              // Clear bilingual explanation
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.3)),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.tv_off_rounded, color: Color(0xFFFBBF24), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        t('Live Score Only', 'শুধুমাত্র লাইভ স্কোর'),
                        style: const TextStyle(color: Color(0xFFFDE68A), fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t(
                          'You can follow the live score here, but the TV channel broadcasting this match is not available on your active ISP Live TV IP.',
                          'আপনি এখানে এই ম্যাচের লাইভ স্কোর দেখতে পারবেন, তবে ম্যাচটি যে টিভি চ্যানেলে দেখানো হচ্ছে সেটি আপনার বর্তমান চালু থাকা ISP Live TV IP-তে নেই।',
                        ),
                        style: const TextStyle(color: Colors.white70, fontSize: 12.2, height: 1.45),
                      ),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                if (onBrowseLiveTv != null) ...[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        onBrowseLiveTv();
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Colors.white24),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                      icon: const Icon(Icons.live_tv_rounded, size: 16),
                      label: Text(t('Live TV', 'লাইভ টিভি'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    child: Text(t('Got it', 'বুঝেছি'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
    ),
  );
}
