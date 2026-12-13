import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';

/// On-device media conversion with FFmpegKit (minimal build: core ffmpeg,
/// enough for stream-copy remuxing without re-encoding).
class MediaConverter {
  /// Remuxes a downloaded MPEG-TS file (HLS video+audio, e.g. YouTube
  /// 1080p/4K60 HLS) into a single MP4 by stream copy — no re-encode, so
  /// it is fast and lossless. Returns the new .mp4 path on success and
  /// null on any failure (the original .ts stays untouched then).
  Future<String?> remuxTsToMp4(String tsPath) async {
    try {
      final input = File(tsPath);
      if (!await input.exists()) return null;

      final lower = tsPath.toLowerCase();
      final outPath = lower.endsWith('.ts')
          ? '${tsPath.substring(0, tsPath.length - 3)}.mp4'
          : '$tsPath.mp4';

      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        tsPath,
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        outPath,
      ]);
      // The minimal package does not export ReturnCode, so check the
      // session state by name instead ('completed' on success).
      final state = await session.getState();
      if (state.name != 'completed') {
        final out = File(outPath);
        if (await out.exists()) await out.delete();
        return null;
      }

      final output = File(outPath);
      if (!await output.exists() || await output.length() == 0) return null;
      return outPath;
    } catch (_) {
      return null;
    }
  }

  /// Downloads a DASH (.mpd) stream and muxes the best audio+video into
  /// a single MP4 with FFmpeg's DASH demuxer (stream copy).
  Future<bool> downloadDashToMp4(
    String mpdUrl,
    String outPath, {
    String? userAgent,
    String? cookieHeader,
  }) async {
    try {
      final out = File(outPath);
      await out.parent.create(recursive: true);
      final args = <String>['-y'];
      if (userAgent != null && userAgent.isNotEmpty) {
        args.addAll(['-user_agent', '$userAgent\r\n']);
      }
      if (cookieHeader != null && cookieHeader.isNotEmpty) {
        args.addAll(['-headers', 'Cookie: $cookieHeader\r\n']);
      }
      args.addAll([
        '-i',
        mpdUrl,
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        outPath,
      ]);
      final session = await FFmpegKit.executeWithArguments(args);
      final state = await session.getState();
      if (state.name != 'completed') return false;
      return await out.exists() && await out.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Muxes separate video+audio files into one MP4 (stream copy).
  Future<bool> mergeAudioVideo(
    String videoPath,
    String audioPath,
    String outPath,
  ) async {
    try {
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        videoPath,
        '-i',
        audioPath,
        '-c',
        'copy',
        '-movflags',
        '+faststart',
        outPath,
      ]);
      final state = await session.getState();
      if (state.name != 'completed') return false;
      final out = File(outPath);
      return await out.exists() && await out.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Extracts the audio track of [inputPath] into [outPath].
  /// Tries MP3 320K (needs libmp3lame) and falls back to AAC/M4A when the
  /// FFmpeg build has no MP3 encoder. Returns outPath or null.
  Future<String?> extractAudio(
    String inputPath,
    String outPath, {
    bool preferMp3 = true,
    int bitrateKbps = 320,
  }) async {
    try {
      final input = File(inputPath);
      if (!await input.exists()) return null;

      if (preferMp3) {
        final mp3Path = outPath.toLowerCase().endsWith('.mp3')
            ? outPath
            : '$outPath.mp3';
        if (await _runArgs([
          '-y',
          '-i',
          inputPath,
          '-vn',
          '-c:a',
          'libmp3lame',
          '-b:a',
          '${bitrateKbps}k',
          mp3Path,
        ])) {
          return mp3Path;
        }
      }

      final m4aPath = outPath.toLowerCase().endsWith('.m4a')
          ? outPath
          : '$outPath.m4a';
      if (await _runArgs([
        '-y',
        '-i',
        inputPath,
        '-vn',
        '-c:a',
        'aac',
        '-b:a',
        '${bitrateKbps > 256 ? 256 : bitrateKbps}k',
        m4aPath,
      ])) {
        return m4aPath;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<bool> _runArgs(List<String> args) async {
    try {
      final session = await FFmpegKit.executeWithArguments(args);
      final state = await session.getState();
      if (state.name != 'completed') return false;
      final outPath = args.last;
      final out = File(outPath);
      return await out.exists() && await out.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Trims [inputPath] from [startSec] to [endSec] by stream copy and
  /// replaces the original file with the trimmed result (same path).
  /// Returns the path on success, null on failure (original untouched
  /// unless the final replace already happened).
  Future<String?> trimFile(String inputPath, int startSec, int endSec) async {
    try {
      final input = File(inputPath);
      if (!await input.exists() || endSec <= startSec || startSec < 0) {
        return null;
      }
      final dot = inputPath.lastIndexOf('.');
      final ext = dot > 0 ? inputPath.substring(dot) : '.mp4';
      final tmpPath = '$inputPath.trimtmp$ext';

      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-i',
        inputPath,
        '-ss',
        '$startSec',
        '-to',
        '$endSec',
        '-c',
        'copy',
        tmpPath,
      ]);
      final state = await session.getState();
      final tmp = File(tmpPath);
      if (state.name != 'completed' ||
          !await tmp.exists() ||
          await tmp.length() == 0) {
        if (await tmp.exists()) await tmp.delete();
        return null;
      }
      await input.delete();
      await tmp.rename(inputPath);
      return inputPath;
    } catch (_) {
      return null;
    }
  }
}
