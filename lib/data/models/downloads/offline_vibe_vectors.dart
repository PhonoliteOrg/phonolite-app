import 'dart:convert';
import 'dart:typed_data';

/// A track's VIBE vectors as its server sent them with the offline metadata, for VIBE shuffle offline.
///
/// [vectors] holds the opening vector and then the body vector, 72 numbers each, every number stored as 127 times
/// its value in a signed byte.
class OfflineVibeVectors {
  /// Numbers in the two vectors together.
  static const int length = 144;

  /// The model that produced the vectors, such as `vibe-small-v1`. Vectors from different models are not comparable.
  final String model;
  final Int8List vectors;

  const OfflineVibeVectors._(this.model, this.vectors);

  /// The vectors in [bytes], or null when [model] is blank or [bytes] does not hold [length] numbers. Bytes read as
  /// unsigned are taken as their signed values.
  static OfflineVibeVectors? of(String? model, List<int>? bytes) {
    final name = model?.trim() ?? '';
    if (name.isEmpty || bytes == null || bytes.length != length) {
      return null;
    }

    // Int8List keeps the low eight bits of each value, so 255 from a BLOB or base64 reads back as -1.
    return OfflineVibeVectors._(name, Int8List.fromList(bytes));
  }

  /// Reads the `vibe` field of offline metadata: `{"model": ..., "vectors": <base64>}`. An absent, null or malformed
  /// field is null, and the track is left out of VIBE offline as if its server had no vectors for it.
  static OfflineVibeVectors? fromJson(Object? value) {
    if (value is! Map) {
      return null;
    }

    final model = value['model'];
    final encoded = value['vectors'];
    if (model is! String || encoded is! String) {
      return null;
    }

    try {
      return of(model, base64Decode(encoded));
    } on FormatException {
      // The field is optional: a value that is not base64 counts as missing, like any other malformed one.
      return null;
    }
  }

  /// The vectors as stored, one byte per number.
  Uint8List get bytes => Uint8List.sublistView(vectors);

  Map<String, dynamic> toJson() => {'model': model, 'vectors': base64Encode(bytes)};
}
