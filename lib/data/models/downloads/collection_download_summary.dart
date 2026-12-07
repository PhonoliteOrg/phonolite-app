import 'package:phonolite_app/data/models/downloads/download_status.dart';

class CollectionDownloadSummary {
  final int total;
  final int downloaded;
  final int active;
  final int failed;
  final OfflineDownloadStatus? requestStatus;

  const CollectionDownloadSummary({
    required this.total,
    required this.downloaded,
    required this.active,
    required this.failed,
    this.requestStatus,
  });

  bool get isComplete => total > 0 && downloaded >= total;

  bool get canStart => total > 0 && active == 0 && !isComplete && !_hasPendingRequest;

  bool get _hasPendingRequest => switch (requestStatus) {
    OfflineDownloadStatus.queued ||
    OfflineDownloadStatus.preparing ||
    OfflineDownloadStatus.downloading ||
    OfflineDownloadStatus.validating ||
    OfflineDownloadStatus.paused ||
    OfflineDownloadStatus.removing => true,
    OfflineDownloadStatus.downloaded ||
    OfflineDownloadStatus.failed ||
    OfflineDownloadStatus.corrupt ||
    OfflineDownloadStatus.canceled ||
    null => false,
  };

  OfflineDownloadStatus? get status {
    if (isComplete) {
      return OfflineDownloadStatus.downloaded;
    }

    if (_hasPendingRequest ||
        requestStatus == OfflineDownloadStatus.failed ||
        requestStatus == OfflineDownloadStatus.corrupt) {
      return requestStatus;
    }

    if (active > 0) {
      return OfflineDownloadStatus.downloading;
    }

    return failed > 0 ? OfflineDownloadStatus.failed : null;
  }

  String get label {
    final statusLabel = switch (status) {
      OfflineDownloadStatus.queued => 'Queued',
      OfflineDownloadStatus.preparing => 'Preparing',
      OfflineDownloadStatus.downloading => 'Downloading',
      OfflineDownloadStatus.validating => 'Validating',
      OfflineDownloadStatus.paused => 'Paused',
      OfflineDownloadStatus.removing => 'Removing',
      OfflineDownloadStatus.failed || OfflineDownloadStatus.corrupt => 'Retry Downloads',
      OfflineDownloadStatus.downloaded => 'Downloaded',
      OfflineDownloadStatus.canceled || null => null,
    };

    if (statusLabel != null) {
      return statusLabel;
    }

    if (downloaded > 0) {
      return 'Download Missing';
    }

    return 'Download Album';
  }
}
