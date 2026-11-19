import 'dart:io';
import 'dart:math';

/// Publishes a complete sibling file. The previous contents survive a failed write.
Future<void> replaceFileAtomically(File target, Future<void> Function(File) write) async {
  final nonce = Random.secure().nextInt(1 << 32);
  final temporary = File('${target.path}.${DateTime.now().microsecondsSinceEpoch}.$nonce.tmp');
  await temporary.create(exclusive: true);

  try {
    await write(temporary);
    await temporary.rename(target.path);
  } finally {
    if (await temporary.exists()) await temporary.delete();
  }
}
