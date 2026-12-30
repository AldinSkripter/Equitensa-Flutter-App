import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'api_client.dart';

class PayUpload {
  PayUpload(this.api);
  final ApiClient api;
  String? _id;
  bool cancelled = false;
  void check() {
    if (cancelled) throw const ApiException(400, 'UPLOAD_CANCELLED');
  }

  Future<void> discard() async {
    cancelled = true;
    final id = _id;
    _id = null;
    if (id != null) {
      try {
        await api.mobile!.request('DELETE', '/pay-imports/$id');
      } catch (_) {
        /* Server expires orphaned uploads. */
      }
    }
  }

  Future<String> transfer(String name, int size, Stream<Uint8List> stream, void Function(double) progress) async {
    if (size < 1 || size > 1073741824) throw const ApiException(413, 'INVALID_FILE_SIZE');
    final job = (await api.postJson('/pay-imports', {'name': name, 'size': size}))['job'];
    final id = _id = job['id'] as String;
    try {
      check();
      final length = job['chunkBytes'] as int;
      if (length < 1 || length > 4194304) throw const ApiException(400, 'INVALID_CHUNK_SIZE');
      final buffer = Uint8List(length);
      int used = 0, index = 0, total = 0;
      await for (final block in stream) {
        check();
        if (total + used + block.length > size) throw const ApiException(400, 'FILE_CHANGED');
        for (int pos = 0; pos < block.length;) {
          final count = (length - used).clamp(0, block.length - pos);
          buffer.setRange(used, used + count, block, pos);
          used += count;
          pos += count;
          if (used == length || total + used == size) {
            final chunk = Uint8List.sublistView(buffer, 0, used);
            final r = await api.mobile!.request(
              'PUT',
              '/pay-imports/$id/chunks/$index',
              bytes: chunk,
              headers: {'Content-Type': 'application/octet-stream', 'X-Chunk-SHA256': sha256.convert(chunk).toString()},
            );
            check();
            if (r.statusCode != 200) throw ApiException(r.statusCode, 'CHUNK_FAILED');
            total += used;
            index++;
            used = 0;
            progress(total / size);
          }
        }
      }
      if (total != size) throw const ApiException(400, 'FILE_CHANGED');
      return id;
    } catch (_) {
      await discard();
      rethrow;
    }
  }

  Future<void> process(String kind, Map<String, dynamic> options) async {
    check();
    final path = '/pay-imports/$_id';
    var job = (await api.postJson('$path/process', {
      'kind': kind,
      for (final k in ['headerRow', 'sheet', 'encoding', 'recordPath', 'zipEntry'])
        if (options[k] != null) k: options[k],
    }))['job'];
    while (['queued', 'processing'].contains(job['status'])) {
      await Future<void>.delayed(const Duration(seconds: 2));
      check();
      job = (await api.getJson(path))['job'];
    }
    check();
    if (!['ready', 'needs_selection'].contains(job['status'])) throw ApiException(422, job['error'] ?? 'INVALID_FILE');
  }
}
