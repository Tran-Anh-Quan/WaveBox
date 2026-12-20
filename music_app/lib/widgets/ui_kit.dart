import 'dart:io';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../models/song.dart';

/// Nền Aurora Glow (đốm sáng tím/hồng mờ trên nền tối sâu) cho toàn app.
class AuroraBackground extends StatelessWidget {
  final Widget child;
  const AuroraBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (!dark) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE9FE), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: child,
      );
    }
    return Container(
      color: AppTheme.bgDark,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Đốm sáng tím-hồng góc trên phải
          Positioned(
            top: -110,
            right: -90,
            child: IgnorePointer(
              child: Container(
                width: 340,
                height: 340,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFA855F7).withOpacity(0.42),
                      const Color(0xFFEC4899).withOpacity(0.16),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
          ),
          // Đốm sáng hồng-tím góc dưới trái
          Positioned(
            bottom: -90,
            left: -100,
            child: IgnorePointer(
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFFEC4899).withOpacity(0.32),
                      const Color(0xFF7C3AED).withOpacity(0.14),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.5, 1.0],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Nút pill gradient tím-hồng phát sáng nhẹ (vd: "+ Thêm mới").
class GradientPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback onTap;
  const GradientPillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: AppTheme.gradientBox(radius: 999),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.white),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Base URL backend dùng để ghép đường dẫn tương đối như `/covers/...`.
/// Được gán khi app khởi động (xem main.dart) từ ApiClient.baseUrl.
String artBaseUrl = 'https://wavebox-backend-5riw.onrender.com';

bool _isRemote(String uri) =>
    uri.startsWith('http://') ||
    uri.startsWith('https://') ||
    uri.startsWith('/covers/') ||
    uri.startsWith('/songs/');

/// Chuẩn hóa artUri online thành URL tuyệt đối để Image.network tải được.
String resolveArtUrl(String uri) {
  if (uri.startsWith('http://') || uri.startsWith('https://')) return uri;
  final base = artBaseUrl.endsWith('/')
      ? artBaseUrl.substring(0, artBaseUrl.length - 1)
      : artBaseUrl;
  return '$base$uri';
}

/// Ảnh bìa bài hát: ưu tiên hiển thị artUri thật (online/local), fallback GradientArt.
/// Ảnh luôn được crop đúng tỉ lệ 1:1 qua BoxFit.cover + ClipRRect.
class SongArt extends StatelessWidget {
  final String? artUri;
  final double size;
  final double radius;
  final IconData fallbackIcon;
  final double iconSize;
  const SongArt({
    super.key,
    this.artUri,
    this.size = 48,
    this.radius = 14,
    this.fallbackIcon = Icons.music_note_rounded,
    this.iconSize = 24,
  });

  @override
  Widget build(BuildContext context) {
    final hasArt = artUri != null && artUri!.isNotEmpty;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            GradientArt(
              size: size,
              radius: radius,
              icon: fallbackIcon,
              iconSize: iconSize,
            ),
            if (hasArt)
              _isRemote(artUri!)
                  ? Image.network(
                      resolveArtUrl(artUri!),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      cacheWidth: (size * 2.5).toInt(),
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    )
                  : Image.file(
                      File(artUri!),
                      width: size,
                      height: size,
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      cacheWidth: (size * 2.5).toInt(),
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
          ],
        ),
      ),
    );
  }
}

/// Bộ component dùng chung — nguồn sự thật duy nhất cho design toàn app.
class GradientArt extends StatelessWidget {
  final double size;
  final double radius;
  final IconData icon;
  final double iconSize;
  const GradientArt(
      {super.key,
      required this.size,
      this.radius = 14,
      this.icon = Icons.music_note_rounded,
      this.iconSize = 24});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: AppTheme.gradientBox(radius: radius),
      child: Icon(icon, color: Colors.white, size: iconSize),
    );
  }
}

class SourcePill extends StatelessWidget {
  final bool isOnline;
  final bool isDownloaded;
  const SourcePill(
      {super.key, required this.isOnline, this.isDownloaded = false});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: dark
                ? Colors.white.withOpacity(0.09)
                : Colors.black.withOpacity(0.06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
                color: dark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.black.withOpacity(0.06)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(isOnline ? Icons.cloud_outlined : Icons.phone_android_rounded,
                  size: 12,
                  color: dark ? Colors.white70 : Colors.black54),
              const SizedBox(width: 4),
              Text(isOnline ? 'Online' : 'Máy',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: dark ? Colors.white70 : Colors.black54)),
            ],
          ),
        ),
        if (isDownloaded)
          Container(
            margin: const EdgeInsets.only(left: 4),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.download_done_rounded,
                size: 12, color: Colors.greenAccent),
          ),
      ],
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onSeeAll;
  const SectionHeader(
      {super.key,
      required this.title,
      this.subtitle,
      this.actionLabel,
      this.onSeeAll});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 17)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        style: TextStyle(
                            fontSize: 12,
                            color: dark
                                ? Colors.white.withOpacity(0.55)
                                : Colors.black54)),
                  ),
              ],
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(actionLabel ?? 'Xem tất cả'),
                  const Icon(Icons.chevron_right_rounded, size: 18),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  const EmptyState(
      {super.key,
      required this.icon,
      required this.title,
      this.subtitle,
      this.actionLabel,
      this.onAction});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: AppTheme.softCard(context, radius: 24),
              child: Icon(icon,
                  size: 36,
                  color: dark ? const Color(0xFFE879F9) : AppTheme.seed),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            if (subtitle != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(subtitle!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: dark
                            ? Colors.white.withOpacity(0.6)
                            : Colors.black54)),
              ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 18),
              GradientPillButton(
                icon: Icons.add_rounded,
                label: actionLabel!,
                onTap: onAction!,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SongTile extends StatelessWidget {
  final Song song;
  final int index;
  final bool isFav;
  final VoidCallback onPlay;
  final VoidCallback onToggleFav;
  final VoidCallback onDetail;
  final VoidCallback? onDelete;
  final bool showDelete;

  const SongTile({
    super.key,
    required this.song,
    required this.index,
    required this.isFav,
    required this.onPlay,
    required this.onToggleFav,
    required this.onDetail,
    this.onDelete,
    this.showDelete = false,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: AppTheme.softCard(context, radius: AppTheme.rLg),
      child: ListTile(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        leading: Stack(
          children: [
            SongArt(artUri: song.artUri, size: 50, radius: 14, iconSize: 24),
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(999)),
                child: Text('${index + 1}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ),
        title: Text(song.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${song.artist} • ${song.album}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 12,
                      color: dark
                          ? Colors.white.withOpacity(0.55)
                          : Colors.black54)),
              const SizedBox(height: 4),
              SourcePill(
                  isOnline: song.isOnline,
                  isDownloaded: song.isDownloaded),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(isFav
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded),
              color: isFav ? Colors.pinkAccent : (dark ? Colors.white54 : Colors.black45),
              tooltip: isFav ? 'Bỏ thích' : 'Thích',
              onPressed: onToggleFav,
            ),
            IconButton(
              icon: Icon(Icons.more_vert_rounded,
                  color: dark ? Colors.white54 : Colors.black45),
              tooltip: 'Chi tiết',
              onPressed: onDetail,
            ),
            if (showDelete && !song.isOnline && onDelete != null)
              IconButton(
                icon: Icon(Icons.delete_outline_rounded,
                    color: dark ? Colors.white54 : Colors.black45),
                tooltip: 'Xóa khỏi máy',
                onPressed: onDelete,
              ),
          ],
        ),
        onTap: onPlay,
        onLongPress: onDetail,
      ),
    );
  }
}

class GradientHeaderCard extends StatelessWidget {
  final IconData icon;
  final String? artUri;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final EdgeInsets margin;
  const GradientHeaderCard(
      {super.key,
      required this.icon,
      this.artUri,
      required this.title,
      required this.subtitle,
      this.trailing,
      this.margin = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    final hasArt = artUri != null && artUri!.trim().isNotEmpty;
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.gradientBox(radius: AppTheme.rXl),
      child: Row(
        children: [
          hasArt
              ? SongArt(
                  artUri: artUri,
                  size: 54,
                  radius: 16,
                  fallbackIcon: icon,
                  iconSize: 30,
                )
              : Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: Colors.white, size: 30),
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 17)),
                const SizedBox(height: 2),
                Text(subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 12, height: 1.4)),
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 8),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class MenuCard extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String? artUri;
  final bool showArt;
  final bool circularArt;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  const MenuCard(
      {super.key,
      required this.icon,
      this.iconColor,
      this.artUri,
      this.showArt = false,
      this.circularArt = false,
      required this.title,
      required this.subtitle,
      this.trailing,
      this.onTap});

  @override
  Widget build(BuildContext context) {
    final useSongArt = showArt || (artUri != null && artUri!.trim().isNotEmpty);
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      decoration: AppTheme.softCard(context),
      child: ListTile(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: useSongArt
            ? SongArt(
                artUri: artUri,
                size: 46,
                radius: circularArt ? 23 : 13,
                fallbackIcon: icon,
                iconSize: 22,
              )
            : Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: (iconColor ?? const Color(0xFF7C3AED)).withOpacity(0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor ?? const Color(0xFFA78BFA)),
              ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white.withOpacity(0.55)
                    : Colors.black54)),
        trailing: trailing ??
            Icon(Icons.chevron_right_rounded,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white38
                    : Colors.black26),
        onTap: onTap,
      ),
    );
  }
}

class DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const DetailRow({super.key, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 130,
              child: Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      color: dark
                          ? Colors.white.withOpacity(0.5)
                          : Colors.black54))),
          Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13, height: 1.4))),
        ],
      ),
    );
  }
}
