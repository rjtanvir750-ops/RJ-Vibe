import 'dart:convert';

import 'package:dio/dio.dart';

/// A media stream discovered inside a normal web page.
class ExtractedMedia {
  const ExtractedMedia({
    required this.url,
    required this.isHls,
    this.title,
  });

  final String url;
  final bool isHls;
  final String? title;
}

/// Finds a downloadable video stream (direct file or HLS playlist) inside an
/// ordinary web page, so links like Facebook/TikTok/publisher pages can be
/// saved without any external server.
class PageMediaExtractor {
  PageMediaExtractor(this._dio);

  final Dio _dio;

  static final RegExp _videoExt = RegExp(
    r'''(https?://[^\s"'<>\\]+?\.(?:mp4|m4v|webm|mov|m3u8|mp3|m4a)(?:\?[^\s"'<>\\]*)?)''',
    caseSensitive: false,
  );

  static final RegExp _relativeExt = RegExp(
    r'''["']([^"']+?\.(?:mp4|m4v|webm|mov|m3u8)(?:\?[^"']*)?)["']''',
    caseSensitive: false,
  );

  static final RegExp _ogVideo = RegExp(
    r'''<meta[^>]+property=["']og:video(?::url|:secure_url)?["'][^>]+content=["']([^"']+)["']''',
    caseSensitive: false,
  );

  static final RegExp _title = RegExp(
    r'''<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']''',
    caseSensitive: false,
  );

  /// Returns the best candidate for [pageUrl], or null when nothing is found.
  Future<ExtractedMedia?> extract(String pageUrl) async {
    final uri = Uri.tryParse(pageUrl);
    if (uri == null || !uri.hasScheme) return null;

    String html;
    try {
      final res = await _dio.get<String>(
        pageUrl,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
          headers: const {'Accept': 'text/html,application/xhtml+xml'},
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      html = res.data ?? '';
    } catch (_) {
      return null;
    }

    if (html.isEmpty) return null;
    final normalized = _unescape(html);

    final candidates = <String>[];
    for (final match in _ogVideo.allMatches(normalized)) {
      candidates.add(match.group(1)!);
    }
    for (final match in _videoExt.allMatches(normalized)) {
      candidates.add(match.group(1)!);
    }
    for (final match in _relativeExt.allMatches(normalized)) {
      candidates.add(match.group(1)!);
    }

    final resolved = <String>[];
    for (final raw in candidates) {
      var value = raw.trim();
      if (value.isEmpty) continue;
      if (value.startsWith('//')) value = '${uri.scheme}:$value';
      if (value.startsWith('blob:') || value.startsWith('data:')) continue;
      final absolute = uri.resolve(value).toString();
      if (!absolute.startsWith('http')) continue;
      if (!resolved.contains(absolute)) resolved.add(absolute);
    }

    if (resolved.isEmpty) return null;

    final hls = resolved.where((u) => _extOf(u) == 'm3u8').toList();
    final direct = resolved.where((u) => _extOf(u) != 'm3u8').toList();
    final chosen = hls.isNotEmpty
        ? hls.first
        : direct.firstWhere(
            (u) => _extOf(u) == 'mp4' || _extOf(u) == 'm4v',
            orElse: () => direct.first,
          );

    String? pageTitle;
    final titleMatch = _title.firstMatch(normalized);
    if (titleMatch != null) {
      pageTitle = _decodeEntities(titleMatch.group(1)!).trim();
      if (pageTitle.isEmpty) pageTitle = null;
    }

    return ExtractedMedia(
      url: chosen,
      isHls: _extOf(chosen) == 'm3u8',
      title: pageTitle,
    );
  }

  String _extOf(String url) {
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? '';
    final dot = path.lastIndexOf('.');
    if (dot < 0) return '';
    return path.substring(dot + 1);
  }

  String _unescape(String html) {
    return html
        .replaceAll(r'\u002F', '/')
        .replaceAll(r'\/', '/')
        .replaceAll(r'\u0026', '&')
        .replaceAll('&amp;', '&');
  }

  String _decodeEntities(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>');
  }

  /// Quick sanity check that an URL looks like HTML we can parse.
  static bool looksLikePage(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return uri.scheme == 'http' || uri.scheme == 'https';
  }

  /// Exposed for tests/debugging.
  static String prettyJson(Object data) => const JsonEncoder.withIndent('  ').convert(data);
}
