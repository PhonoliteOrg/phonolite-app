import 'package:phonolite_app/data/models/downloads/download_status.dart';

class ArtistDownloadSummary {
  final int total;
  final int downloaded;
  final int active;
  final int failed;
  final bool hasActiveArtistJob;
  final bool hasDownloadScope;

  const ArtistDownloadSummary({
    required this.total,
    required this.downloaded,
    required this.active,
    required this.failed,
    required this.hasActiveArtistJob,
    required this.hasDownloadScope,
  });

  bool get isComplete => total > 0 && downloaded >= total;

  bool get canStart =>
      hasDownloadScope &&
      !hasActiveArtistJob &&
      !isComplete &&
      (total == 0 || downloaded + active < total || failed > 0);

  OfflineDownloadStatus? get status {
    if (hasActiveArtistJob || (active > 0 && !canStart)) {
      return OfflineDownloadStatus.downloading;
    }

    if (isComplete) {
      return OfflineDownloadStatus.downloaded;
    }

    if (failed > 0) {
      return OfflineDownloadStatus.failed;
    }

    return null;
  }

  String get label {
    final statusLabel = switch (status) {
      OfflineDownloadStatus.downloading => 'Downloading',
      OfflineDownloadStatus.downloaded => 'Downloaded',
      OfflineDownloadStatus.failed => 'Retry Downloads',
      _ => null,
    };
    if (statusLabel != null) return statusLabel;

    if (downloaded > 0 || active > 0) {
      return 'Download Missing';
    }

    return 'Download Artist';
  }
}
