import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../player/player_controller.dart';
import 'ui_kit.dart';

String fmt(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$m:$s';
}

/// Mini player: card nổi, artwork gradient, progress mảnh.
class MiniPlayer extends StatelessWidget {
  final VoidCallback onTap;
  const MiniPlayer({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pc = context.watch<PlayerController>();
    final s = pc.current;
    if (s == null) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        decoration: AppTheme.softCard(context, radius: 22),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 8, 8),
                child: Row(
                  children: [
                    SongArt(
                      artUri: s.artUri,
                      size: 46,
                      radius: 13,
                      iconSize: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 14)),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: s.isOnline
                                      ? Colors.greenAccent
                                      : const Color(0xFFA78BFA),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  s.isOnline
                                      ? 'Backblaze Cloud • Online'
                                      : '${s.artist} • Thiết bị',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: dark
                                          ? Colors.white.withOpacity(0.65)
                                          : Colors.black54),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 40,
                      height: 40,
                      decoration: AppTheme.gradientBox(radius: 999),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(
                            pc.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 24),
                        tooltip: pc.playing ? 'Tạm dừng' : 'Phát',
                        onPressed: pc.toggle,
                      ),
                    ),
                    IconButton(
                        icon: const Icon(Icons.skip_next_rounded),
                        tooltip: 'Bài tiếp theo',
                        onPressed: pc.next),
                  ],
                ),
              ),
              // Thanh tiến độ chỉ lắng nghe position/duration, không rebuild
              // cả mini player mỗi lần position thay đổi.
              ValueListenableBuilder<Duration>(
                valueListenable: pc.positionNotifier,
                builder: (context, pos, _) {
                  final total = pc.duration.inMilliseconds;
                  final fraction = total == 0
                      ? 0.0
                      : pos.inMilliseconds.clamp(0, total).toDouble() /
                          total.toDouble();
                  return SizedBox(
                    height: 3,
                    child: Stack(
                      children: [
                        Container(
                            color: dark
                                ? Colors.white.withOpacity(0.08)
                                : Colors.black.withOpacity(0.08)),
                        FractionallySizedBox(
                          widthFactor: fraction.clamp(0.0, 1.0),
                          child: Container(
                            decoration: const BoxDecoration(
                                gradient: AppTheme.brandGradient),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
