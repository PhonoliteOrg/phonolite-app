import 'package:phonolite_app/data/models/auth/auth_state.dart';
import 'package:phonolite_app/data/models/app/action_scope.dart';
import 'package:phonolite_app/data/models/playback/vehicle_item.dart';

enum VehicleFailure {
  unauthorized,
  serverUnavailable,
  missingArtist,
  missingAlbum,
  missingPlaylist,
  localEmpty,
  likedEmpty,
  customEmpty,
}

sealed class VehicleResponse {
  const VehicleResponse();
}

class VehicleCommandResult extends VehicleResponse {
  final VehicleFailure? failure;

  const VehicleCommandResult.ok() : failure = null;

  const VehicleCommandResult.failure(VehicleFailure this.failure);
}

class VehicleItems extends VehicleResponse {
  final List<VehicleItem> items;

  VehicleItems(Iterable<VehicleItem> items) : items = List.unmodifiable(items);
}

class VehicleSourceState extends VehicleResponse {
  final bool serverAvailable;
  final bool localAvailable;
  final ActionScope? playbackScope;

  const VehicleSourceState({required this.serverAvailable, required this.localAvailable, this.playbackScope});

  bool get hasAnySource => serverAvailable || localAvailable;

  @override
  bool operator ==(Object other) =>
      other is VehicleSourceState &&
      serverAvailable == other.serverAvailable &&
      localAvailable == other.localAvailable &&
      playbackScope == other.playbackScope;

  @override
  int get hashCode => Object.hash(serverAvailable, localAvailable, playbackScope);
}

class VehicleAuthorizationState extends VehicleResponse {
  final bool authorized;
  final bool hasSession;
  final SessionStatus status;

  const VehicleAuthorizationState({required this.authorized, required this.hasSession, required this.status});
}

class VehicleLibraryStatus extends VehicleResponse {
  final bool likedAvailable;
  final VehicleFailure? failure;

  const VehicleLibraryStatus({required this.likedAvailable, this.failure});
}
