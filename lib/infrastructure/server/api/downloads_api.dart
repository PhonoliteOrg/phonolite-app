import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'package:phonolite_app/data/models/server/download_batch_manifest.dart';
import 'package:phonolite_app/data/models/server/download_job_v2.dart';
import 'package:phonolite_app/data/models/server/server_capabilities.dart';
import 'package:phonolite_app/data/models/server/api_exception.dart';
import 'package:phonolite_app/data/models/server/track_download_stream.dart';
import 'package:phonolite_app/infrastructure/server/api/json_api_endpoint.dart';
import 'package:phonolite_app/infrastructure/server/transport/api_transport.dart';

class DownloadsApi extends JsonApiEndpoint {
  static const int _batchSize = 64;

  final String Function(String trackId) _trackDownloadUrl;

  DownloadsApi(super.transport, {required this._trackDownloadUrl});

  Future<DownloadBatchManifest> createDownloadBatch(List<String> trackIds, {String? clientBatchId}) async {
    if (trackIds.length <= _batchSize) {
      return _createDownloadBatchPage(trackIds, clientBatchId: clientBatchId);
    }

    final manifests = <DownloadBatchManifest>[];
    // The legacy server treats client_batch_id as a correlation ID and does not persist batch state.
    for (var offset = 0; offset < trackIds.length; offset += _batchSize) {
      final end = offset + _batchSize < trackIds.length ? offset + _batchSize : trackIds.length;
      manifests.add(await _createDownloadBatchPage(trackIds.sublist(offset, end), clientBatchId: clientBatchId));
    }
    final first = manifests.first;
    return DownloadBatchManifest(
      schemaVersion: first.schemaVersion,
      batchId: first.batchId,
      createdAt: first.createdAt,
      items: [for (final manifest in manifests) ...manifest.items],
      unavailable: [for (final manifest in manifests) ...manifest.unavailable],
    );
  }

  Future<DownloadBatchManifest> _createDownloadBatchPage(List<String> trackIds, {String? clientBatchId}) async {
    final payload = <String, dynamic>{
      'track_ids': trackIds,
      if (clientBatchId != null && clientBatchId.trim().isNotEmpty) 'client_batch_id': clientBatchId.trim(),
    };

    return postValue('/download/batches', payload, DownloadBatchManifest.fromJson);
  }

  Future<ServerCapabilities> fetchCapabilities() async {
    return getValue(
      '/server/capabilities',
      ServerCapabilities.fromJson,
      timeout: ApiTransport.healthRequestTimeout,
      retryable: false,
    );
  }

  Future<DownloadJobV2> createDownloadJob({
    required String clientId,
    required String clientRequestId,
    required DownloadJobScopeV2 scope,
    String profile = 'original',
  }) async {
    return postValue('/download/jobs', {
      'client_id': clientId,
      'client_request_id': clientRequestId,
      'scope': scope.toJson(),
      'profile': profile,
    }, DownloadJobV2.fromJson);
  }

  Future<DownloadJobV2> fetchDownloadJob(String jobId) =>
      getValue('/download/jobs/${ApiTransport.encodePathSegment(jobId)}', DownloadJobV2.fromJson);

  Future<List<DownloadJobV2>> fetchDownloadJobs({String? clientId, String? scopeKind, String? scopeId}) async {
    final query = <String, String>{
      if (clientId != null && clientId.trim().isNotEmpty) 'client_id': clientId.trim(),
      if (scopeKind != null && scopeKind.trim().isNotEmpty) 'scope_kind': scopeKind.trim(),
      if (scopeId != null && scopeId.trim().isNotEmpty) 'scope_id': scopeId.trim(),
    };
    // Uri builds the same encodeQueryComponent encoding the hand-joined string used.
    final suffix = query.isEmpty ? '' : '?${Uri(queryParameters: query).query}';

    return getValues('/download/jobs$suffix', DownloadJobV2.fromJson);
  }

  Future<void> applyDownloadJobAction({required String jobId, required String action}) async {
    final encoded = ApiTransport.encodePathSegment(jobId);

    await transport.postVoid('/download/jobs/$encoded/actions', {'action': action});
  }

  String buildTrackDownloadUrl(String trackId) {
    final encoded = ApiTransport.encodePathSegment(trackId);

    return '${transport.baseUrl}/download/tracks/$encoded';
  }

  String buildDownloadUrl(String trackId, {String? downloadUrl}) {
    final value = downloadUrl?.trim();

    if (value == null || value.isEmpty) {
      return _trackDownloadUrl(trackId);
    }

    if (value.startsWith('http://') || value.startsWith('https://')) {
      return value;
    }

    if (value.startsWith('/api/')) {
      final root = transport.ensureRoot(transport.baseUrl);

      return '${root.endsWith('/') ? root.substring(0, root.length - 1) : root}$value';
    }

    if (value.startsWith('/')) {
      return '${transport.baseUrl}$value';
    }

    return '${transport.baseUrl}/$value';
  }

  Future<TrackDownloadStream> openTrackDownload(
    String trackId, {
    int? startByte,
    String? ifRange,
    Duration timeout = ApiTransport.defaultRequestTimeout,
  }) async {
    void configure(http.AbortableRequest request) {
      request.headers.addAll(transport.buildHeaders());

      if (startByte != null && startByte > 0) {
        request.headers[HttpHeaders.rangeHeader] = 'bytes=$startByte-';

        if (ifRange != null && ifRange.trim().isNotEmpty) {
          request.headers[HttpHeaders.ifRangeHeader] = ifRange.trim();
        }
      }
    }

    final response = await transport.sendStreamed(
      'GET',
      Uri.parse(_trackDownloadUrl(trackId)),
      timeout: timeout,
      configure: configure,
    );

    if (response.statusCode != 200 && response.statusCode != 206) {
      final body = await response.stream.bytesToString();

      throw ApiException(response.statusCode, body);
    }

    return TrackDownloadStream(
      statusCode: response.statusCode,
      stream: response.stream,
      contentLength: response.contentLength == null || response.contentLength! < 0 ? null : response.contentLength,
      contentRange: response.headers[HttpHeaders.contentRangeHeader],
      contentType: response.headers[HttpHeaders.contentTypeHeader],
      contentDisposition: response.headers['content-disposition'],
      etag: response.headers[HttpHeaders.etagHeader],
      sha256: response.headers['x-phonolite-sha256'],
    );
  }
}
