import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

/// Downloads HTTP Live Streaming (.m3u8) videos without ffmpeg by fetching the
/// segments listed in the playlist and joining them into a single .ts file.
class HlsDownloader {
  HlsDownloader(this._dio);

  final Dio _dio;

  bool matches(String url) {
    final path = (Uri.tryParse(url)?.path ?? '').toLowerCase();
    return path.endsWith('.m3u8');
  }

  Future<bool> download({
    required String url,
    required String savePath,
    required void Function(int received, int total) onProgress,
    required bool Function() isCancelled,
    int bytesPerSecond = 0,
  }) async {
    final baseUri = Uri.parse(url);
    var playlist = await _fetchPlaylist(baseUri);
    var mediaUri = baseUri;

    if (playlist.contains('#EXT-X-STREAM-INF')) {
      final variant = _bestVariant(playlist);
      if (variant == null) {
        throw Exception('HLS playlist does not contain a playable variant.');
      }
      mediaUri = baseUri.resolve(variant);
      playlist = await _fetchPlaylist(mediaUri);
    }

    if (playlist.contains('#EXT-X-KEY') && !playlist.contains('METHOD=NONE')) {
      throw Exception(
        'This HLS stream is encrypted (AES/DRM) and cannot be saved.',
      );
    }

    final lines = const LineSplitter().convert(playlist);
    final segments = <String>[];
    final initSegments = <String>[];
    var totalDuration = 0.0;
    var pendingDuration = 0.0;
    final durations = <double>[];

    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-MAP:')) {
        final match = RegExp(r'URI="([^"]+)"').firstMatch(line);
        if (match != null)
          initSegments.add(mediaUri.resolve(match.group(1)!).toString());
      } else if (line.startsWith('#EXTINF:')) {
        final value = line.substring(8).split(',').first;
        pendingDuration = double.tryParse(value) ?? 0;
        totalDuration += pendingDuration;
        durations.add(pendingDuration);
      } else if (!line.startsWith('#')) {
        segments.add(mediaUri.resolve(line).toString());
      }
    }

    if (segments.isEmpty) {
      throw Exception('HLS playlist contains no segments.');
    }

    final file = File(savePath);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    var received = 0;
    var downloadedDuration = 0.0;
    var index = 0;
    var cancelled = false;

    final stopwatch = Stopwatch()..start();
    try {
      for (final initUrl in initSegments) {
        final bytes = await _fetchBytes(initUrl);
        sink.add(bytes);
        received += bytes.length;
      }

      for (final segmentUrl in segments) {
        if (isCancelled()) {
          cancelled = true;
          break;
        }
        final bytes = await _fetchBytes(
          segmentUrl,
          referer: mediaUri.toString(),
        );
        sink.add(bytes);
        received += bytes.length;
        downloadedDuration += index < durations.length ? durations[index] : 0;
        index++;
        final fraction = totalDuration > 0
            ? (downloadedDuration / totalDuration).clamp(0.0, 1.0)
            : 0.0;
        final estimate = fraction > 0.02 ? (received / fraction).round() : 0;
        onProgress(received, estimate);
        if (bytesPerSecond > 0) {
          final expectedMs = (received * 1000) ~/ bytesPerSecond;
          final elapsedMs = stopwatch.elapsedMilliseconds;
          if (expectedMs > elapsedMs) {
            await Future.delayed(
              Duration(milliseconds: expectedMs - elapsedMs),
            );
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
      throw Exception('HLS download produced an empty file.');
    }
    onProgress(length, length);
    return true;
  }

  Future<String> _fetchPlaylist(Uri uri) async {
    final res = await _dio.get<String>(
      uri.toString(),
      options: Options(
        responseType: ResponseType.plain,
        receiveTimeout: const Duration(minutes: 2),
      ),
    );
    return res.data ?? '';
  }

  Future<List<int>> _fetchBytes(String url, {String? referer}) async {
    final res = await _dio.get<List<int>>(
      url,
      options: Options(
        responseType: ResponseType.bytes,
        headers: referer == null ? null : {'Referer': referer},
        receiveTimeout: const Duration(minutes: 3),
      ),
    );
    return res.data ?? const <int>[];
  }

  String? _bestVariant(String playlist) {
    final lines = const LineSplitter().convert(playlist);
    String? best;
    var bestBandwidth = -1;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (!line.startsWith('#EXT-X-STREAM-INF')) continue;
      final match = RegExp(r'BANDWIDTH=(\d+)').firstMatch(line);
      final bandwidth = int.tryParse(match?.group(1) ?? '') ?? 0;
      var j = i + 1;
      while (j < lines.length &&
          (lines[j].trim().isEmpty || lines[j].trim().startsWith('#'))) {
        j++;
      }
      if (j < lines.length && bandwidth >= bestBandwidth) {
        bestBandwidth = bandwidth;
        best = lines[j].trim();
      }
    }
    return best;
  }
}
