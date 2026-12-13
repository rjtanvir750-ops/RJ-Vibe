import 'package:flutter/material.dart';

String formatDuration(int seconds) {
  if (seconds <= 0) return '0:00';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '$m:${s.toString().padLeft(2, '0')}';
}

/// 11423 -> "11.4K", 757000 -> "757K", 3500000 -> "3.5M".
String formatCount(int count) {
  if (count <= 0) return '';
  if (count >= 1000000000) {
    return '${(count / 1000000000).toStringAsFixed(1)}B';
  }
  if (count >= 1000000) {
    return '${(count / 1000000).toStringAsFixed(1)}M';
  }
  if (count >= 1000) {
    final k = count / 1000;
    return k >= 100
        ? '${k.round()}K'
        : '${k.toStringAsFixed(1).replaceAll('.0', '')}K';
  }
  return '$count';
}

/// "20261211" -> "2 days ago"; "" -> "".
String relativeFromYmd(String ymd) {
  if (ymd.length != 8) return '';
  final year = int.tryParse(ymd.substring(0, 4));
  final month = int.tryParse(ymd.substring(4, 6));
  final day = int.tryParse(ymd.substring(6, 8));
  if (year == null || month == null || day == null) return '';
  final date = DateTime(year, month, day);
  final diff = DateTime.now().difference(date);
  if (diff.inDays <= 0) return 'today';
  if (diff.inDays == 1) return '1 day ago';
  if (diff.inDays < 7) return '${diff.inDays} days ago';
  if (diff.inDays < 30) return '${diff.inDays ~/ 7} weeks ago';
  if (diff.inDays < 365) return '${diff.inDays ~/ 30} months ago';
  final years = diff.inDays ~/ 365;
  return years == 1 ? '1 year ago' : '$years years ago';
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  double size = bytes.toDouble();
  int unitIndex = 0;
  while (size >= 1024 && unitIndex < units.length - 1) {
    size /= 1024;
    unitIndex++;
  }
  final decimals = unitIndex >= 2 ? 1 : 0;
  return '${size.toStringAsFixed(decimals)} ${units[unitIndex]}';
}

bool isDirectMediaUrl(String url) {
  final lower = url.toLowerCase().split('?').first;
  return lower.endsWith('.mp4') ||
      lower.endsWith('.mp3') ||
      lower.endsWith('.m4a') ||
      lower.endsWith('.webm') ||
      lower.endsWith('.mov') ||
      lower.endsWith('.m3u8') ||
      lower.endsWith('.aac') ||
      lower.endsWith('.wav');
}

bool isImageUrl(String url) {
  final lower = url.toLowerCase().split('?').first;
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.bmp');
}

String? extractYouTubeId(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host.contains('youtu.be')) {
    return uri.pathSegments.isNotEmpty ? uri.pathSegments.first : null;
  }
  if (host.contains('youtube.com')) {
    if (uri.pathSegments.contains('shorts') && uri.pathSegments.length >= 2) {
      return uri.pathSegments.last;
    }
    if (uri.pathSegments.contains('embed') && uri.pathSegments.length >= 2) {
      return uri.pathSegments.last;
    }
    return uri.queryParameters['v'];
  }
  return null;
}

void showAppSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message, style: const TextStyle(color: Colors.white)),
      backgroundColor: isError
          ? const Color(0xFFB91C1C)
          : const Color(0xFF27272E),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );
}
