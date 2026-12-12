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
}
