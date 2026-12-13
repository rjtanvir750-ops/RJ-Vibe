import 'dart:convert';

import 'package:dio/dio.dart';

/// A media stream discovered inside a normal web page.
class ExtractedMedia {
  const ExtractedMedia({
    required this.url,
    required this.isHls,
    this.title,
    this.audioUrl,
  });

  final String url;
  final bool isHls;
  final String? title;

  /// Separate audio track URL (video+audio need merging after download).
  final String? audioUrl;
}

/// Finds a downloadable video stream (direct file or HLS playlist) inside an
/// ordinary web page, so links like Facebook/TikTok/publisher pages can be
/// saved without any external server.
class PageMediaExtractor {
  PageMediaExtractor(this._dio, {this.ytdlpExtract});

  final Dio _dio;

  /// Optional yt-dlp bridge (native Python engine): given a page URL and
  /// optional cookie header, returns the yt-dlp JSON info string.
  final Future<String?> Function(String url, String? cookieHeader)?
      ytdlpExtract;

  static final RegExp _videoExt = RegExp(
    r'''(https?://[^\s"'<>\\]+?\.(?:mp4|m4v|webm|mov|m3u8|mpd|mp3|m4a)(?:\?[^\s"'<>\\]*)?)''',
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

  /// Same meta tag with attributes in the other order (content first),
  /// plus the Twitter/X player stream tag.
  static final RegExp _ogVideoRev = RegExp(
    r'''<meta[^>]+content=["']([^"']+)["'][^>]+(?:property|name)=["'](?:og:video(?::url|:secure_url)?|twitter:player:stream)["']''',
    caseSensitive: false,
  );

  /// JSON-embedded direct-play URLs (TikTok downloadAddr/playAddr,
  /// schema.org contentUrl, and similar site/player payloads).
  static final RegExp _jsonVideoKey = RegExp(
    r'''"(?:downloadAddr|playAddr|contentUrl|videoUrl|video_url|streamUrl|download_url|hdUrl|hd_url|srcUrl)"\s*:\s*"(https?://[^"]+)"''',
    caseSensitive: false,
  );

  /// Direct X/Twitter media files (video.twimg.com mp4/m3u8 links).
  static final RegExp _twimgVideo = RegExp(
    r'''(https?://video\.twimg\.com/[^\s"'<>\\]+)''',
    caseSensitive: false,
  );

  /// Facebook HD direct links inside page JSON.
  static final RegExp _fbHd = RegExp(
    r'''"(?:browser_native_hd_url|hd_url|hdSrc)"\s*:\s*"(https?://[^"]+)"''',
    caseSensitive: false,
  );

  static final RegExp _title = RegExp(
    r'''<meta[^>]+property=["']og:title["'][^>]+content=["']([^"']+)["']''',
    caseSensitive: false,
  );

  /// Returns the best candidate for [pageUrl], or null when nothing is found.
  /// [cookieHeader] (from the in-app browser session) lets extraction
  /// work on pages that need the visitor to be signed in.
  Future<ExtractedMedia?> extract(String pageUrl, {String? cookieHeader}) async {
    final uri = Uri.tryParse(pageUrl);
    if (uri == null || !uri.hasScheme) return null;

    final host = uri.host.toLowerCase();
    try {
      if (host.contains('vimeo.com') && !host.contains('player.vimeo.com')) {
        final vm = await _extractVimeo(uri, cookieHeader);
        if (vm != null) return vm;
      } else if (host.contains('dailymotion.com') || host.contains('dai.ly')) {
        final dm = await _extractDailymotion(uri, cookieHeader);
        if (dm != null) return dm;
      } else if (host.contains('reddit.com')) {
        final rd = await _extractReddit(uri, cookieHeader);
        if (rd != null) return rd;
      } else if (host.contains('soundcloud.com')) {
        final sc = await _extractSoundCloud(uri, cookieHeader);
        if (sc != null) return sc;
      }
    } catch (_) {}

    String html;
    try {
      final res = await _dio.get<String>(
        pageUrl,
        options: Options(
          responseType: ResponseType.plain,
          receiveTimeout: const Duration(seconds: 20),
          headers: {
            'Accept': 'text/html,application/xhtml+xml',
            if (cookieHeader != null && cookieHeader.isNotEmpty)
              'Cookie': cookieHeader,
          },
          validateStatus: (code) => code != null && code < 500,
        ),
      );
      html = res.data ?? '';
    } catch (_) {
      return null;
    }

    if (html.isEmpty) return null;
    final normalized = _unescape(html);

    final baseUri = uri;
    String? resolveOne(String raw) {
      var value = raw.trim();
      if (value.isEmpty) return null;
      if (value.startsWith('//')) value = '${baseUri.scheme}:$value';
      if (value.startsWith('blob:') || value.startsWith('data:')) return null;
      final absolute = baseUri.resolve(value).toString();
      if (!absolute.startsWith('http')) return null;
      return absolute;
    }

    List<String> resolveAll(Iterable<String> raws) {
      final out = <String>[];
      for (final raw in raws) {
        final resolved = resolveOne(raw);
        if (resolved != null && !out.contains(resolved)) out.add(resolved);
      }
      return out;
    }

    // Priority: JSON-embedded direct-play URLs (TikTok/Facebook players),
    // then og:video meta tags (both attribute orders), then any media
    // URL found anywhere in the page (absolute or relative).
    final priority = resolveAll([
      for (final m in _twimgVideo.allMatches(normalized))
        if (m.group(1)!.contains('.mp4') || m.group(1)!.contains('.m3u8'))
          m.group(1)!,
      for (final m in _fbHd.allMatches(normalized)) m.group(1)!,
      for (final m in _jsonVideoKey.allMatches(normalized)) m.group(1)!,
    ]);
    final og = resolveAll([
      for (final m in _ogVideo.allMatches(normalized)) m.group(1)!,
      for (final m in _ogVideoRev.allMatches(normalized)) m.group(1)!,
    ]);
    final rest = resolveAll([
      for (final m in _videoExt.allMatches(normalized)) m.group(1)!,
      for (final m in _relativeExt.allMatches(normalized)) m.group(1)!,
    ]);

    if (priority.isEmpty && og.isEmpty && rest.isEmpty) {
      // Last resort: the bundled yt-dlp engine handles pages our HTML
      // scraping cannot (JS players, embeds, exotic sites).
      final viaYtdlp = await _extractViaYtdlp(uri, cookieHeader);
      if (viaYtdlp != null) return viaYtdlp;
      return null;
    }

    final String chosen;
    if (priority.isNotEmpty) {
      // A direct MP4 from the player payload beats everything else.
      chosen = priority.firstWhere(
        (u) => _extOf(u) == 'mp4' || _extOf(u) == 'm4v',
        orElse: () => priority.first,
      );
    } else {
      final pool = [...og, ...rest];
      final hlsPool = pool.where((u) => _extOf(u) == 'm3u8').toList();
      chosen = hlsPool.isNotEmpty
          ? hlsPool.first
          : pool.firstWhere(
              (u) => _extOf(u) == 'mp4' || _extOf(u) == 'm4v',
              orElse: () => pool.first,
            );
    }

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

  Map<String, String> _headersWithCookie(String? cookieHeader) {
    return {
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      if (cookieHeader != null && cookieHeader.isNotEmpty)
        'Cookie': cookieHeader,
    };
  }

  Future<ExtractedMedia?> _extractVimeo(Uri uri, String? cookieHeader) async {
    String? id;
    for (final seg in uri.pathSegments.reversed) {
      if (RegExp(r'^\d+$').hasMatch(seg)) {
        id = seg;
        break;
      }
    }
    if (id == null) return null;
    final res = await _dio.get<dynamic>(
      'https://player.vimeo.com/video/$id/config',
      options: Options(
        responseType: ResponseType.json,
        headers: _headersWithCookie(cookieHeader),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final data = res.data;
    if (data is! Map) return null;
    final request = data['request'];
    if (request is! Map) return null;
    final files = request['files'];
    if (files is! Map) return null;
    final progressive = files['progressive'];
    if (progressive is! List || progressive.isEmpty) return null;

    Map? best;
    var bestScore = -1;
    for (final f in progressive) {
      if (f is! Map) continue;
      final url = f['url']?.toString();
      if (url == null || url.isEmpty) continue;
      final score = (((f['width'] as num?)?.toInt() ?? 0) * 100000) +
          ((f['bitrate'] as num?)?.toInt() ?? 0);
      if (score > bestScore) {
        bestScore = score;
        best = f;
      }
    }
    if (best == null) return null;
    final video = data['video'];
    return ExtractedMedia(
      url: best['url'].toString(),
      isHls: false,
      title: video is Map ? video['title']?.toString() : null,
    );
  }

  Future<ExtractedMedia?> _extractDailymotion(
    Uri uri,
    String? cookieHeader,
  ) async {
    String? id;
    for (final seg in uri.pathSegments) {
      if (seg.startsWith('video/')) {
        id = seg.substring(6);
        break;
      }
    }
    if (id == null) {
      for (final seg in uri.pathSegments.reversed) {
        if (seg.isNotEmpty) {
          id = seg;
          break;
        }
      }
    }
    if (id == null || id.isEmpty) return null;
    final res = await _dio.get<dynamic>(
      'https://www.dailymotion.com/player/metadata/video/$id',
      options: Options(
        responseType: ResponseType.json,
        headers: _headersWithCookie(cookieHeader),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final data = res.data;
    if (data is! Map) return null;
    final qualities = data['qualities'];
    String? picked;
    if (qualities is Map) {
      for (final key in ['2160', '1440', '1080', '720', '480', '360', '240']) {
        final v = qualities[key];
        if (v is List && v.isNotEmpty && v.first is Map) {
          picked = (v.first as Map)['url']?.toString();
          if (picked != null && picked.isNotEmpty) break;
        }
      }
    }
    if (picked == null || picked.isEmpty) return null;
    return ExtractedMedia(
      url: picked,
      isHls: picked.contains('.m3u8'),
      title: data['title']?.toString(),
    );
  }

  Future<ExtractedMedia?> _extractReddit(Uri uri, String? cookieHeader) async {
    final jsonUrl = '${uri.scheme}://${uri.host}${uri.path}.json?raw_json=1';
    final res = await _dio.get<dynamic>(
      jsonUrl,
      options: Options(
        responseType: ResponseType.json,
        headers: _headersWithCookie(cookieHeader),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final data = res.data;
    if (data is! List || data.isEmpty) return null;
    final first = data.first;
    if (first is! Map) return null;
    final listing = first['data'];
    if (listing is! Map) return null;
    final children = listing['children'];
    if (children is! List || children.isEmpty || children.first is! Map) {
      return null;
    }
    final postData = (children.first as Map)['data'];
    if (postData is! Map) return null;
    final title = postData['title']?.toString();

    ExtractedMedia? fromVideoMap(Map? rv) {
      if (rv == null) return null;
      final fb = rv['fallback_url']?.toString();
      if (fb != null && fb.isNotEmpty) {
        return ExtractedMedia(
          url: fb,
          isHls: fb.contains('.m3u8'),
          title: title,
        );
      }
      final dash = rv['dash_url']?.toString();
      if (dash != null && dash.isNotEmpty) {
        return ExtractedMedia(url: dash, isHls: false, title: title);
      }
      return null;
    }

    final preview = postData['preview'];
    if (preview is Map) {
      final rp = preview['reddit_video_preview'];
      if (rp is Map) {
        final found = fromVideoMap(rp.cast<String, dynamic>());
        if (found != null) return found;
      }
    }
    final media = postData['media'];
    if (media is Map) {
      final rv = media['reddit_video'];
      if (rv is Map) {
        final found = fromVideoMap(rv.cast<String, dynamic>());
        if (found != null) return found;
      }
    }
    final secure = postData['secure_media'];
    if (secure is Map) {
      final rv = secure['reddit_video'];
      if (rv is Map) {
        final found = fromVideoMap(rv.cast<String, dynamic>());
        if (found != null) return found;
      }
    }
    return null;
  }

  Future<ExtractedMedia?> _extractSoundCloud(
    Uri uri,
    String? cookieHeader,
  ) async {
    final res = await _dio.get<String>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          ..._headersWithCookie(cookieHeader),
          'Accept': 'text/html,application/xhtml+xml',
        },
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final html = res.data ?? '';
    if (html.isEmpty) return null;
    final cid = RegExp(r'"client_id"\s*:\s*"([^"]+)"').firstMatch(html)?.group(1) ??
        RegExp(r'clientId\s*:\s*"([^"]+)"').firstMatch(html)?.group(1);
    final tid = RegExp(r'soundcloud:tracks:(\d+)').firstMatch(html)?.group(1) ??
        RegExp(r'"track_id"\s*:\s*(\d+)').firstMatch(html)?.group(1);
    if (cid == null || tid == null) return null;

    final api = await _dio.get<dynamic>(
      'https://api-v2.soundcloud.com/tracks/$tid?client_id=$cid',
      options: Options(
        responseType: ResponseType.json,
        headers: _headersWithCookie(cookieHeader),
        validateStatus: (code) => code != null && code < 500,
      ),
    );
    final data = api.data;
    if (data is! Map) return null;
    final media = data['media'];
    if (media is! Map) return null;
    final transcodes = media['transcodes'];
    if (transcodes is! List) return null;
    for (final t in transcodes) {
      if (t is! Map) continue;
      final format = t['format'];
      final url = t['url']?.toString();
      if (url == null || url.isEmpty) continue;
      if (format is Map && format['protocol'] == 'progressive') {
        final withKey = url.contains('client_id=')
            ? url
            : '$url${url.contains('?') ? '&' : '?'}client_id=$cid';
        return ExtractedMedia(
          url: withKey,
          isHls: false,
          title: data['title']?.toString(),
        );
      }
    }
    return null;
  }

  Future<ExtractedMedia?> _extractViaYtdlp(
    Uri uri,
    String? cookieHeader,
  ) async {
    final fn = ytdlpExtract;
    if (fn == null) return null;
    String? raw;
    try {
      raw = await fn(uri.toString(), cookieHeader);
    } catch (_) {
      return null;
    }
    if (raw == null || raw.isEmpty) return null;
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map || decoded['error'] != null) return null;
    final formats = decoded['formats'];
    if (formats is! List || formats.isEmpty) return null;
    final title = decoded['title']?.toString();

    int score(Map f) {
      final h = (f['height'] as num?)?.toInt() ?? 0;
      final w = (f['width'] as num?)?.toInt() ?? 0;
      final tbr = (f['tbr'] as num?)?.toInt() ?? 0;
      return h * 100000 + w * 100 + tbr;
    }

    Map? bestMuxed;
    Map? bestVideo;
    Map? bestAudio;
    for (final f in formats) {
      if (f is! Map) continue;
      final furl = f['url']?.toString();
      if (furl == null || furl.isEmpty) continue;
      final vc = f['vcodec']?.toString() ?? '';
      final ac = f['acodec']?.toString() ?? '';
      final hasV = vc.isNotEmpty && vc != 'none';
      final hasA = ac.isNotEmpty && ac != 'none';
      if (hasV && hasA) {
        if (bestMuxed == null || score(f) > score(bestMuxed)) bestMuxed = f;
      } else if (hasV) {
        if (bestVideo == null || score(f) > score(bestVideo)) bestVideo = f;
      } else if (hasA) {
        final tbr = (f['tbr'] as num?)?.toInt() ?? 0;
        final bestTbr = (bestAudio?['tbr'] as num?)?.toInt() ?? 0;
        if (bestAudio == null || tbr > bestTbr) bestAudio = f;
      }
    }

    if (bestMuxed != null) {
      final u = bestMuxed['url'].toString();
      return ExtractedMedia(
        url: u,
        isHls: u.contains('.m3u8'),
        title: title,
      );
    }
    if (bestVideo != null && bestAudio != null) {
      return ExtractedMedia(
        url: bestVideo['url'].toString(),
        isHls: false,
        title: title,
        audioUrl: bestAudio['url'].toString(),
      );
    }
    if (bestVideo != null) {
      final u = bestVideo['url'].toString();
      return ExtractedMedia(url: u, isHls: u.contains('.m3u8'), title: title);
    }
    if (bestAudio != null) {
      return ExtractedMedia(
        url: bestAudio['url'].toString(),
        isHls: false,
        title: title,
      );
    }
    return null;
  }

  /// Audio-only stream (best bitrate) for "Music Playlist" downloads.
  Future<ExtractedMedia?> extractAudioOnly(
    String pageUrl, {
    String? cookieHeader,
  }) async {
    final fn = ytdlpExtract;
    if (fn == null) return null;
    String? raw;
    try {
      raw = await fn(pageUrl, cookieHeader);
    } catch (_) {
      return null;
    }
    if (raw == null || raw.isEmpty) return null;
    dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map || decoded['error'] != null) return null;
    final formats = decoded['formats'];
    if (formats is! List) return null;
    Map? bestAudio;
    int bestTbr = 0;
    for (final f in formats) {
      if (f is! Map) continue;
      final furl = f['url']?.toString();
      if (furl == null || furl.isEmpty) continue;
      final vc = f['vcodec']?.toString() ?? '';
      final ac = f['acodec']?.toString() ?? '';
      final hasV = vc.isNotEmpty && vc != 'none';
      final hasA = ac.isNotEmpty && ac != 'none';
      if (!hasA || hasV) continue;
      final tbr = (f['tbr'] as num?)?.toInt() ?? 0;
      if (bestAudio == null || tbr > bestTbr) {
        bestAudio = f;
        bestTbr = tbr;
      }
    }
    if (bestAudio == null) return null;
    return ExtractedMedia(
      url: bestAudio['url'].toString(),
      isHls: false,
      title: decoded['title']?.toString(),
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
