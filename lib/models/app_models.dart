import 'package:flutter/material.dart';

class CategoryItem {
  final String id;
  final String name;
  final IconData icon;
  final Color color;

  const CategoryItem({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
  });
}

class MediaItem {
  final String id;
  final String category;
  final String title;
  final String channel;
  final String views;
  final String publishedAt;
  final int durationSec;
  final String thumbnailAsset;
  final String url;
  final String? directStreamUrl;
  final String quality;
  final bool isLive;

  const MediaItem({
    required this.id,
    required this.category,
    required this.title,
    required this.channel,
    required this.views,
    required this.publishedAt,
    required this.durationSec,
    required this.thumbnailAsset,
    required this.url,
    this.directStreamUrl,
    this.quality = '1080p',
    this.isLive = false,
  });

  String get playableUrl => directStreamUrl ?? url;
}

enum DownloadStatus { queued, downloading, paused, completed, failed }

class DownloadTask {
  final String id;
  final String title;
  final String url;
  final String filePath;
  final String thumbnailAsset;
  final String quality;
  final String format;
  final int totalBytes;
  final int downloadedBytes;
  final double progress;
  final DownloadStatus status;
  final String createdAt;
  final bool isPrivate;
  final int durationSec;
  final String? errorMessage;
  final int streamTag;
  final String source;
  final int trimStartSec;
  final int trimEndSec;
  final int scheduledAtMs;
  final String? audioUrl;

  const DownloadTask({
    required this.id,
    required this.title,
    required this.url,
    required this.filePath,
    required this.thumbnailAsset,
    required this.quality,
    required this.format,
    required this.totalBytes,
    required this.downloadedBytes,
    required this.progress,
    required this.status,
    required this.createdAt,
    this.isPrivate = false,
    this.durationSec = 0,
    this.errorMessage,
    this.streamTag = 0,
    this.trimStartSec = 0,
    this.trimEndSec = 0,
    this.scheduledAtMs = 0,
    this.audioUrl,
    this.source = 'direct',
  });

  DownloadTask copyWith({
    String? filePath,
    String? format,
    int? durationSec,
    int? trimStartSec,
    int? trimEndSec,
    int? scheduledAtMs,
    String? audioUrl,
    int? totalBytes,
    int? downloadedBytes,
    double? progress,
    DownloadStatus? status,
    bool? isPrivate,
    String? errorMessage,
    int? streamTag,
  }) {
    return DownloadTask(
      id: id,
      title: title,
      url: url,
      filePath: filePath ?? this.filePath,
      thumbnailAsset: thumbnailAsset,
      quality: quality,
      format: format ?? this.format,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      progress: progress ?? this.progress,
      status: status ?? this.status,
      createdAt: createdAt,
      isPrivate: isPrivate ?? this.isPrivate,
      durationSec: durationSec ?? this.durationSec,
      trimStartSec: trimStartSec ?? this.trimStartSec,
      trimEndSec: trimEndSec ?? this.trimEndSec,
      scheduledAtMs: scheduledAtMs ?? this.scheduledAtMs,
      audioUrl: audioUrl ?? this.audioUrl,
      errorMessage: errorMessage,
      streamTag: streamTag ?? this.streamTag,
      source: source,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'filePath': filePath,
        'thumbnailAsset': thumbnailAsset,
        'quality': quality,
        'format': format,
        'totalBytes': totalBytes,
        'downloadedBytes': downloadedBytes,
        'progress': progress,
        'status': status.name,
        'createdAt': createdAt,
        'isPrivate': isPrivate,
        'durationSec': durationSec,
        'errorMessage': errorMessage,
        'streamTag': streamTag,
        'source': source,
        'trimStartSec': trimStartSec,
        'trimEndSec': trimEndSec,
        'scheduledAtMs': scheduledAtMs,
        'audioUrl': audioUrl,
      };

  factory DownloadTask.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'completed';
    final parsedStatus = DownloadStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => DownloadStatus.failed,
    );
    return DownloadTask(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Media File',
      url: json['url'] as String? ?? '',
      filePath: json['filePath'] as String? ?? '',
      thumbnailAsset: json['thumbnailAsset'] as String? ?? 'assets/images/cinema.jpg',
      quality: json['quality'] as String? ?? '1080p',
      format: json['format'] as String? ?? 'MP4',
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      downloadedBytes: (json['downloadedBytes'] as num?)?.toInt() ?? 0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      status: parsedStatus == DownloadStatus.downloading ? DownloadStatus.paused : parsedStatus,
      createdAt: json['createdAt'] as String? ?? '',
      isPrivate: json['isPrivate'] as bool? ?? false,
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
      errorMessage: json['errorMessage'] as String?,
      streamTag: (json['streamTag'] as num?)?.toInt() ?? 0,
      source: json['source'] as String? ?? 'direct',
      trimStartSec: (json['trimStartSec'] as num?)?.toInt() ?? 0,
      trimEndSec: (json['trimEndSec'] as num?)?.toInt() ?? 0,
      scheduledAtMs: (json['scheduledAtMs'] as num?)?.toInt() ?? 0,
      audioUrl: json['audioUrl'] as String?,
    );
  }
}

class WatchLaterItem {
  final String id;
  final String title;
  final String url;
  final String thumbnailAsset;
  final int durationSec;
  final String savedAt;

  const WatchLaterItem({
    required this.id,
    required this.title,
    required this.url,
    required this.thumbnailAsset,
    required this.durationSec,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'url': url,
        'thumbnailAsset': thumbnailAsset,
        'durationSec': durationSec,
        'savedAt': savedAt,
      };

  factory WatchLaterItem.fromJson(Map<String, dynamic> json) => WatchLaterItem(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        thumbnailAsset: json['thumbnailAsset'] as String? ?? 'assets/images/nature.jpg',
        durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
        savedAt: json['savedAt'] as String? ?? '',
      );
}

class BrowserEntry {
  final String url;
  final String title;
  final String timestamp;

  const BrowserEntry({
    required this.url,
    required this.title,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'title': title,
        'timestamp': timestamp,
      };

  factory BrowserEntry.fromJson(Map<String, dynamic> json) => BrowserEntry(
        url: json['url'] as String? ?? '',
        title: json['title'] as String? ?? '',
        timestamp: json['timestamp'] as String? ?? '',
      );
}

class WatchHistoryItem {
  final String title;
  final String url;
  final String thumbnailAsset;
  final int durationSec;
  final String watchedAt;
  final bool isLocalFile;

  const WatchHistoryItem({
    required this.title,
    required this.url,
    this.thumbnailAsset = 'assets/images/cinema.jpg',
    this.durationSec = 0,
    required this.watchedAt,
    this.isLocalFile = false,
  });

  Map<String, dynamic> toJson() => {
        'title': title,
        'url': url,
        'thumbnailAsset': thumbnailAsset,
        'durationSec': durationSec,
        'watchedAt': watchedAt,
        'isLocalFile': isLocalFile,
      };

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) => WatchHistoryItem(
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        thumbnailAsset: json['thumbnailAsset'] as String? ?? 'assets/images/cinema.jpg',
        durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
        watchedAt: json['watchedAt'] as String? ?? '',
        isLocalFile: json['isLocalFile'] as bool? ?? false,
      );
}

class SiteAccount {
  final String id;
  final String name;
  final String loginUrl;
  final bool isSignedIn;
  final String username;

  const SiteAccount({
    required this.id,
    required this.name,
    required this.loginUrl,
    this.isSignedIn = false,
    this.username = '',
  });

  SiteAccount copyWith({bool? isSignedIn, String? username}) => SiteAccount(
        id: id,
        name: name,
        loginUrl: loginUrl,
        isSignedIn: isSignedIn ?? this.isSignedIn,
        username: username ?? this.username,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'loginUrl': loginUrl,
        'isSignedIn': isSignedIn,
        'username': username,
      };

  factory SiteAccount.fromJson(Map<String, dynamic> json) => SiteAccount(
        id: json['id'] as String,
        name: json['name'] as String,
        loginUrl: json['loginUrl'] as String,
        isSignedIn: json['isSignedIn'] as bool? ?? false,
        username: json['username'] as String? ?? '',
      );
}

class DnsProfile {
  final String id;
  final String name;
  final String endpoint;
  final String description;

  const DnsProfile({
    required this.id,
    required this.name,
    required this.endpoint,
    required this.description,
  });
}

class PortalEntry {
  final int number;
  final String name;
  final String url;
  final String description;

  const PortalEntry({
    required this.number,
    required this.name,
    required this.url,
    required this.description,
  });
}

class AIModelEntry {
  final int id;
  final String name;
  final String provider;
  final String category;
  final String description;
  final String url;
  final String badge;

  const AIModelEntry({
    required this.id,
    required this.name,
    required this.provider,
    required this.category,
    required this.description,
    required this.url,
    required this.badge,
  });
}

/// Video metadata shown on the player page (views, likes, channel, date).
class RemoteVideoInfo {
  final String title;
  final int viewCount;
  final int likeCount;
  final int commentCount;
  final String uploadDate;
  final String uploader;
  final int followerCount;
  final String thumbnail;
  final String description;

  const RemoteVideoInfo({
    required this.title,
    this.viewCount = 0,
    this.likeCount = 0,
    this.commentCount = 0,
    this.uploadDate = '',
    this.uploader = '',
    this.followerCount = 0,
    this.thumbnail = '',
    this.description = '',
  });

  factory RemoteVideoInfo.fromJson(Map<String, dynamic> json) {
    int count(dynamic v) => v is num ? v.toInt() : 0;
    return RemoteVideoInfo(
      title: json['title']?.toString() ?? '',
      viewCount: count(json['view_count']),
      likeCount: count(json['like_count']),
      commentCount: count(json['comment_count']),
      uploadDate: json['upload_date']?.toString() ?? '',
      uploader: json['uploader']?.toString() ?? '',
      followerCount: count(json['channel_follower_count']),
      thumbnail: json['thumbnail']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
    );
  }
}

/// One item of a playlist / channel / album.
class PlaylistEntryItem {
  final String id;
  final String title;
  final String url;
  final int durationSec;
  final String uploader;
  final String thumbnailUrl;

  const PlaylistEntryItem({
    required this.id,
    required this.title,
    required this.url,
    this.durationSec = 0,
    this.uploader = '',
    this.thumbnailUrl = '',
  });

  factory PlaylistEntryItem.fromJson(Map<String, dynamic> json) {
    return PlaylistEntryItem(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      durationSec: json['duration'] is num
          ? (json['duration'] as num).toInt()
          : int.tryParse('${json['duration']}') ?? 0,
      uploader: json['uploader']?.toString() ?? '',
      thumbnailUrl: json['thumbnail']?.toString() ?? '',
    );
  }
}

/// A comment on a video.
class RemoteComment {
  final String author;
  final String text;
  final int likes;

  const RemoteComment({
    required this.author,
    required this.text,
    this.likes = 0,
  });
}

class PlayerRouteArgs {
  final String title;
  final String url;
  final String thumbnailAsset;
  final int durationSec;
  final bool isLocalFile;

  const PlayerRouteArgs({
    required this.title,
    required this.url,
    this.thumbnailAsset = 'assets/images/cinema.jpg',
    this.durationSec = 0,
    this.isLocalFile = false,
  });
}
