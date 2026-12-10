import 'dart:convert';

enum DownloadStatus { queued, downloading, paused, completed, failed }

class DownloadSubtitle {
  const DownloadSubtitle({required this.label, required this.path, this.lang});

  final String label;
  final String path;
  final String? lang;

  Map<String, dynamic> toJson() => {'label': label, 'path': path, if (lang != null) 'lang': lang};

  factory DownloadSubtitle.fromJson(Map<String, dynamic> j) => DownloadSubtitle(
        label: '${j['label'] ?? 'Subtitle'}',
        path: '${j['path'] ?? ''}',
        lang: j['lang'] as String?,
      );
}

/// Immutable domain entity representing a single offline movie or episode download.
class DownloadItem {
  const DownloadItem({
    required this.id,
    required this.titleKey,
    required this.title,
    required this.url,
    required this.filePath,
    this.subtitle = '',
    this.poster,
    this.season,
    this.episode,
    this.subs = const [],
    this.status = DownloadStatus.queued,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.speedBps = 0,
    this.createdAt = 0,
    this.error,
  });

  final String id;
  final String titleKey;
  final String title;
  final String subtitle;
  final String? poster;
  final String url;
  final String filePath;
  final int? season;
  final int? episode;
  final List<DownloadSubtitle> subs;
  final DownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final int speedBps;
  final int createdAt;
  final String? error;

  double get progress => totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;
  int get percent => (progress * 100).round();
  bool get isActive => status == DownloadStatus.downloading || status == DownloadStatus.queued;

  DownloadItem copyWith({
    DownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    int? speedBps,
    List<DownloadSubtitle>? subs,
    String? error,
    bool clearError = false,
  }) =>
      DownloadItem(
        id: id,
        titleKey: titleKey,
        title: title,
        subtitle: subtitle,
        poster: poster,
        url: url,
        filePath: filePath,
        season: season,
        episode: episode,
        subs: subs ?? this.subs,
        status: status ?? this.status,
        receivedBytes: receivedBytes ?? this.receivedBytes,
        totalBytes: totalBytes ?? this.totalBytes,
        speedBps: speedBps ?? this.speedBps,
        createdAt: createdAt,
        error: clearError ? null : (error ?? this.error),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'titleKey': titleKey,
        'title': title,
        'subtitle': subtitle,
        if (poster != null) 'poster': poster,
        'url': url,
        'filePath': filePath,
        if (season != null) 'season': season,
        if (episode != null) 'episode': episode,
        'subs': [for (final s in subs) s.toJson()],
        'status': status.name,
        'receivedBytes': receivedBytes,
        'totalBytes': totalBytes,
        'createdAt': createdAt,
        if (error != null) 'error': error,
      };

  factory DownloadItem.fromJson(Map<String, dynamic> j) {
    final rawStatus = '${j['status'] ?? 'paused'}';
    var st = DownloadStatus.values.where((e) => e.name == rawStatus).firstOrNull ?? DownloadStatus.paused;
    // Any in-flight download from a previous run resumes in paused state so user can tap Resume cleanly
    if (st == DownloadStatus.downloading || st == DownloadStatus.queued) st = DownloadStatus.paused;
    return DownloadItem(
      id: '${j['id'] ?? ''}',
      titleKey: '${j['titleKey'] ?? ''}',
      title: '${j['title'] ?? ''}',
      subtitle: '${j['subtitle'] ?? ''}',
      poster: j['poster'] as String?,
      url: '${j['url'] ?? ''}',
      filePath: '${j['filePath'] ?? ''}',
      season: (j['season'] as num?)?.toInt(),
      episode: (j['episode'] as num?)?.toInt(),
      subs: [
        for (final s in (j['subs'] as List? ?? const []))
          if (s is Map) DownloadSubtitle.fromJson(Map<String, dynamic>.from(s)),
      ],
      status: st,
      receivedBytes: (j['receivedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (j['totalBytes'] as num?)?.toInt() ?? 0,
      createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
      error: j['error'] as String?,
    );
  }

  static String encodeList(List<DownloadItem> list) => jsonEncode([for (final x in list) x.toJson()]);

  static List<DownloadItem> decodeList(String raw) {
    try {
      final list = jsonDecode(raw);
      if (list is! List) return const [];
      return [
        for (final x in list)
          if (x is Map) DownloadItem.fromJson(Map<String, dynamic>.from(x)),
      ];
    } catch (_) {
      return const [];
    }
  }
}
