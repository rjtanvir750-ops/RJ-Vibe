import 'dart:io';

import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../models/app_models.dart';
import '../utils/formatters.dart';

enum YoutubeFormatKind { video, audio }

/// One downloadable option extracted from a YouTube video.
class YoutubeFormat {
  final int tag;
  final String label;
  final String note;
  final String ext;
  final int bytes;
  final YoutubeFormatKind kind;
  final int bitrateKbps;

  /// true when this option comes from YouTube's HLS manifest (can be 720p+).
  final bool isHls;

  const YoutubeFormat({
    required this.tag,
    required this.label,
    required this.note,
    required this.ext,
    required this.bytes,
    required this.kind,
    required this.bitrateKbps,
    this.isHls = false,
  });

  String get sizeText =>
      bytes > 0 ? formatBytes(bytes) : 'Size calculates live';
}

/// One video found by an in-app (Home page) search.
class YoutubeSearchResult {
  final String id;
  final String title;
  final String author;
  final int durationSec;
  final int viewCount;
  final String thumbnailUrl;
  final String url;

  const YoutubeSearchResult({
    required this.id,
    required this.title,
    required this.author,
    required this.durationSec,
    required this.viewCount,
    required this.thumbnailUrl,
    required this.url,
  });

  String get viewsText {
    if (viewCount <= 0) return '';
    if (viewCount >= 1000000) {
      return '${(viewCount / 1000000).toStringAsFixed(1)}M views';
    }
    if (viewCount >= 1000) {
      return '${(viewCount / 1000).toStringAsFixed(1)}K views';
    }
    return '$viewCount views';
  }
}

/// Resolves YouTube streams on-device (no backend needed) and downloads them.
class YoutubeService {
  YoutubeExplode? _yt;

  YoutubeExplode get _client => _yt ??= YoutubeExplode();

  void dispose() {
    _yt?.close();
    _yt = null;
  }

  /// Returns the formats available for [urlOrId], best quality first.
  Future<List<YoutubeFormat>> fetchFormats(String urlOrId) async {
    final manifest = await _client.videos.streams.getManifest(urlOrId);
    final result = <YoutubeFormat>[];

    // HLS variants carry video + audio together and can reach 1080p.
    final hls = manifest.hls.whereType<HlsMuxedStreamInfo>().toList()
      ..sort((a, b) => b.videoResolution.compareTo(a.videoResolution));
    final seenLabels = <String>{};
    for (final s in hls) {
      final label = s.qualityLabel.trim().isNotEmpty
          ? s.qualityLabel.trim()
          : s.videoResolution.toString();
      if (!seenLabels.add(label)) continue;
      result.add(
        YoutubeFormat(
          tag: s.tag,
          label: '$label • HD',
          note: '${_videoNote(label)} • TS • Video + Audio',
          ext: 'ts',
          bytes: s.size.totalBytes,
          kind: YoutubeFormatKind.video,
          bitrateKbps: s.bitrate.kiloBitsPerSecond.round(),
          isHls: true,
        ),
      );
    }

    final muxed = manifest.muxed.toList()
      ..sort((a, b) => b.videoResolution.compareTo(a.videoResolution));
    if (muxed.isNotEmpty) {
      final best = muxed.first;
      result.add(
        YoutubeFormat(
          tag: best.tag,
          label: '${best.qualityLabel} • MP4',
          note: '${_videoNote(best.qualityLabel)} • Video + Audio',
          ext: best.container.name == 'webm' ? 'webm' : 'mp4',
          bytes: best.size.totalBytes,
          kind: YoutubeFormatKind.video,
          bitrateKbps: best.bitrate.kiloBitsPerSecond.round(),
        ),
      );
    }

    final audio = manifest.audioOnly.toList()
      ..sort((a, b) => b.bitrate.compareTo(a.bitrate));
    final seenAudio = <String>{};
    for (final s in audio) {
      final isMp4 = s.container.name == 'mp4';
      final codec = isMp4 ? 'M4A' : 'OPUS';
      final kbps = s.bitrate.kiloBitsPerSecond.round();
      if (!seenAudio.add('$codec$kbps')) continue;
      result.add(
        YoutubeFormat(
          tag: s.tag,
          label: '$codec • $kbps K',
          note: 'Audio only • ${isMp4 ? 'AAC' : 'WEBM'} • Best for music',
          ext: isMp4 ? 'm4a' : 'webm',
          bytes: s.size.totalBytes,
          kind: YoutubeFormatKind.audio,
          bitrateKbps: kbps,
        ),
      );
    }

    if (result.isEmpty) {
      throw Exception('No playable streams found for this video.');
    }
    return result;
  }

  /// Best directly playable stream URL for [urlOrId]: the top HLS muxed
  /// playlist (video+audio), falling back to the best muxed file.
  /// Used for in-app native playback without the YouTube embed chrome.
  ///
  /// With [lowData] the smallest variant that is still watchable
  /// (360p–480p) is chosen, which starts much faster on slow networks.
  Future<String?> bestHlsPlaylistUrl(
    String urlOrId, {
    bool lowData = false,
  }) async {
    try {
      final manifest = await _client.videos.streams.getManifest(urlOrId);
      final hls = manifest.hls.whereType<HlsMuxedStreamInfo>().toList();
      if (hls.isNotEmpty) {
        if (lowData) {
          final small =
              hls.where((s) => _heightOf(s.qualityLabel) <= 480).toList()..sort(
                (a, b) =>
                    _heightOf(b.qualityLabel)
                        .compareTo(_heightOf(a.qualityLabel)),
              );
          if (small.isNotEmpty) return small.first.url.toString();
        }
        hls.sort((a, b) => b.videoResolution.compareTo(a.videoResolution));
        return hls.first.url.toString();
      }
      final muxed = manifest.muxed.toList()
        ..sort((a, b) => b.videoResolution.compareTo(a.videoResolution));
      if (muxed.isNotEmpty) return muxed.first.url.toString();
      return null;
    } catch (_) {
      return null;
    }
  }

  int _heightOf(String qualityLabel) {
    final match = RegExp(r'(\d+)').firstMatch(qualityLabel);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  /// Searches YouTube so anything typed on the Home page shows results
  /// right on the Home page (playable and downloadable), with no web
  /// search engine involved.
  Future<List<YoutubeSearchResult>> searchVideos(
    String query, {
    int? limit,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final list = await _client.search.search(trimmed);
    return list
        .take(limit ?? 30)
        .map(
          (v) => YoutubeSearchResult(
            id: v.id.value,
            title: v.title,
            author: v.author,
            durationSec: v.duration?.inSeconds ?? 0,
            viewCount: v.engagement.viewCount,
            thumbnailUrl: v.thumbnails.highResUrl,
            url: v.url,
          ),
        )
        .toList();
  }

  /// Fast metadata for the player page: one watch-page request through
  /// youtube_explode (no Python/yt-dlp startup, so playback is not slowed
  /// down while details load).
  Future<RemoteVideoInfo?> fetchVideoInfo(String urlOrId) async {
    try {
      final video = await _client.videos.get(urlOrId);
      final uploaded = video.uploadDate;
      return RemoteVideoInfo(
        title: video.title,
        viewCount: video.engagement.viewCount,
        likeCount: video.engagement.likeCount ?? 0,
        uploadDate: uploaded == null ? '' : _ymd(uploaded),
        uploader: video.author,
        thumbnail: video.thumbnails.highResUrl,
        description: video.description,
      );
    } catch (_) {
      return null;
    }
  }

  /// yt-dlp style upload date (YYYYMMDD), which relativeFromYmd() expects.
  String _ymd(DateTime date) {
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '${date.year}$m$d';
  }

  /// YouTube's own related-video list for [urlOrId] — no extra search call.
  Future<List<YoutubeSearchResult>> relatedVideos(String urlOrId) async {
    try {
      final video = await _client.videos.get(urlOrId);
      final related = await _client.videos.getRelatedVideos(video);
      if (related == null) return const [];
      return related
          .take(10)
          .map(
            (v) => YoutubeSearchResult(
              id: v.id.value,
              title: v.title,
              author: v.author,
              durationSec: v.duration?.inSeconds ?? 0,
              viewCount: v.engagement.viewCount,
              thumbnailUrl: v.thumbnails.highResUrl,
              url: v.url,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  String _videoNote(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('144') || lower.contains('240')) return 'Data saver';
    if (lower.contains('360')) return 'Fast saver';
    if (lower.contains('480')) return 'Standard';
    if (lower.contains('720')) return 'HD ready';
    if (lower.contains('1080')) return 'Full HD';
    if (lower.contains('1440') || lower.contains('2160')) return 'Ultra HD';
    return 'Video';
  }

  /// Fetches the caption track of [urlOrId] as WebVTT text (for in-player
  /// subtitle overlay), or null when no captions are available.
  Future<String?> fetchCaptionsText(
    String urlOrId, {
    String? languageCode,
  }) async {
    try {
      final manifest = await _client.videos.closedCaptions.getManifest(urlOrId);
      var tracks = <ClosedCaptionTrackInfo>[];
      if (languageCode != null && languageCode.trim().isNotEmpty) {
        tracks = manifest.getByLanguage(languageCode.trim());
      }
      if (tracks.isEmpty) tracks = manifest.getByLanguage('en');
      if (tracks.isEmpty && manifest.tracks.isNotEmpty) {
        tracks = [manifest.tracks.first];
      }
      if (tracks.isEmpty) return null;

      final track = await _client.videos.closedCaptions.get(tracks.first);
      final buffer = StringBuffer('WEBVTT\n\n');
      for (final caption in track.captions) {
        buffer.writeln(
          '${_vttTime(caption.offset)} --> ${_vttTime(caption.end)}',
        );
        buffer.writeln(caption.text.replaceAll('\n', ' ').trim());
        buffer.writeln();
      }
      return buffer.toString();
    } catch (_) {
      return null;
    }
  }

  /// Saves the caption track of [urlOrId] as a .vtt file next to the video.
  /// Returns the saved path, or null when no captions are available.
  Future<String?> downloadCaptions({
    required String urlOrId,
    required String videoPath,
    String? languageCode,
  }) async {
    final vtt = await fetchCaptionsText(urlOrId, languageCode: languageCode);
    if (vtt == null) return null;
    try {
      final dot = videoPath.lastIndexOf('.');
      final base = dot > 0 ? videoPath.substring(0, dot) : videoPath;
      final target = File('$base.vtt');
      await target.writeAsString(vtt);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  String _vttTime(Duration d) {
    String two(int v) => v.toString().padLeft(2, '0');
    final ms = d.inMilliseconds % 1000;
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}.'
        '${ms.toString().padLeft(3, '0')}';
  }

  StreamInfo _pickStream(StreamManifest manifest, int tag, bool hls) {
    if (hls) {
      final candidates = manifest.hls.whereType<HlsMuxedStreamInfo>().toList();
      for (final s in candidates) {
        if (s.tag == tag) return s;
      }
      if (candidates.isNotEmpty) return candidates.first;
    }
    for (final s in manifest.muxed) {
      if (s.tag == tag) return s;
    }
    for (final s in manifest.audioOnly) {
      if (s.tag == tag) return s;
    }
    if (manifest.muxed.isNotEmpty) return manifest.muxed.first;
    if (manifest.audioOnly.isNotEmpty) return manifest.audioOnly.first;
    return manifest.streams.first;
  }

  /// Downloads the stream with [tag] into [path].
  ///
  /// [onProgress] is called with bytes received and the total size (0 if unknown).
  /// Returns false when the download was cancelled.
  Future<bool> download({
    required String urlOrId,
    required int tag,
    required String path,
    required void Function(int received, int total) onProgress,
    required bool Function() isCancelled,
    bool hls = false,
    int bytesPerSecond = 0,
  }) async {
    final manifest = await _client.videos.streams.getManifest(urlOrId);
    final info = _pickStream(manifest, tag, hls);

    final total = info.size.totalBytes;
    final file = File(path);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    var received = 0;
    var cancelled = false;
    final stopwatch = Stopwatch()..start();
    try {
      await for (final chunk in _client.videos.streams.get(info)) {
        if (isCancelled()) {
          cancelled = true;
          break;
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
        if (bytesPerSecond > 0) {
          final expectedMs = (received * 1000) ~/ bytesPerSecond;
          final elapsedMs = stopwatch.elapsedMilliseconds;
          if (expectedMs > elapsedMs) {
            await Future.delayed(
              Duration(milliseconds: expectedMs - elapsedMs),
            );
            if (isCancelled()) {
              cancelled = true;
              break;
            }
          }
        }
      }
    } finally {
      await sink.flush();
      await sink.close();
    }

    if (cancelled) {
      if (await file.exists()) {
        await file.delete();
      }
      return false;
    }

    final length = await file.exists() ? await file.length() : 0;
    if (length == 0) {
      throw Exception('YouTube returned an empty stream. Try another quality.');
    }
    onProgress(length, length > total ? length : total);
    return true;
  }
}
