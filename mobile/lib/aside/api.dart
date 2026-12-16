import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;
typedef Rows = List<Json>;
const ids = Uuid();
const chunkBytes = 2 * 1024 * 1024;

String clock(int ms) {
  final t = Duration(milliseconds: ms);
  String pad(int v) => v.toString().padLeft(2, '0');
  return [
    if (t.inHours > 0) pad(t.inHours),
    pad(t.inMinutes % 60),
    pad(t.inSeconds % 60),
  ].join(':');
}

class AsideError implements Exception {
  final String message;
  const AsideError(this.message);
  @override
  String toString() => message;
}

class AsideApi {
  AsideApi(String server, this._key, this.id, {http.Client? client})
    : _base = Uri.parse(
        '${server.replaceFirst(RegExp(r'/+$'), '')}/aside-api/v1/',
      ),
      _client = client ?? http.Client();
  final int id;
  final Uri _base;
  final String _key;
  final http.Client _client;
  String get player => 'player/$id';
  String get highlights => '$player/highlights';
  void close() => _client.close();

  Future<http.StreamedResponse> _send(
    String path,
    String method, [
    Object? body,
  ]) async {
    final url = _base.resolve(path);
    if (url.origin != _base.origin || !url.path.startsWith(_base.path)) {
      throw const AsideError('Invalid note address.');
    }
    final req = http.Request(method, url)..followRedirects = false;
    req.headers['Api-Key'] = _key;
    if (method != 'GET') req.headers['X-Voice-Notes'] = '1';
    if (body is List<int>) {
      req.bodyBytes = body;
    } else if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final response = await _client
        .send(req)
        .timeout(const Duration(seconds: 60));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.stream.drain<void>();
      throw AsideError(switch (response.statusCode) {
        401 || 403 => 'Sign in again to access this conversation.',
        404 => 'This passage is unavailable.',
        409 => 'This item has changed or has replies. Refresh and try again.',
        _ => 'The server could not complete that request.',
      });
    }
    return response;
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    final response = await _send(path, method, body);
    final bytes = await response.stream.toBytes().timeout(
      const Duration(seconds: 60),
    );
    return bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes));
  }

  Future<Rows> notes(String guid) async =>
      (await request('notes?episode=${Uri.encodeQueryComponent(guid)}') as List)
          .cast<Json>();
  Future<void> download(String id, File file) async {
    final response = await _send('notes/$id', 'GET');
    await response.stream
        .timeout(const Duration(seconds: 60))
        .pipe(file.openWrite());
  }

  Future<int> upload(String id, File file, bool Function() cancelled) async {
    final length = await file.length();
    if (length == 0 || length > 128 * chunkBytes) {
      throw const AsideError('Recording must be between 1 byte and 256 MiB.');
    }
    final source = await file.open();
    try {
      for (int i = 0; i * chunkBytes < length; i++) {
        if (cancelled()) throw const AsideError('Canceled');
        await request(
          'notes/$id/parts/$i',
          method: 'PUT',
          body: await source.read(chunkBytes),
        );
      }
    } finally {
      await source.close();
    }
    return length;
  }

  Future<String> dictate(File file, bool Function() cancelled) async {
    final job = ids.v4();
    final path = 'dictations/$job';
    try {
      final size = await upload(job, file, cancelled);
      Json result = await request(path, method: 'PUT', body: {'size': size});
      while (result['state'] == 'queued' && !cancelled()) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (cancelled()) break;
        result = await request(path);
      }
      if (result['state'] != 'ready') {
        throw const AsideError('Could not transcribe. Please try again.');
      }
      return result['body'] as String;
    } finally {
      try {
        await request(path, method: 'DELETE');
      } catch (_) {
        /* Server expires abandoned jobs. */
      }
    }
  }
}

// Sentence indices are stable only within the loaded transcript. Notes keep
// their media timestamps even when a transcript is still being generated.
int passageAt(Rows rows, int ms, {int tolerance = 10000}) {
  int low = 0, high = rows.length;
  while (low < high) {
    final mid = (low + high) ~/ 2;
    if (rows[mid]['start'] <= ms) {
      low = mid + 1;
    } else {
      high = mid;
    }
  }
  final prev = low - 1;
  final left = prev < 0 ? tolerance + 1 : ms - (rows[prev]['end'] as int);
  final right = low == rows.length
      ? tolerance + 1
      : (rows[low]['start'] as int) - ms;
  if (left > tolerance && right > tolerance) return -1;
  return left <= right ? prev : low;
}

class PassageIndex {
  final Map<int, Rows> threads = {};
  final Map<int, Rows> marks = {};
  final Set<int> paragraphs = {};
  PassageIndex(Rows rows, Rows notes, Rows highlights) {
    for (final n in notes) {
      (threads[passageAt(rows, n['seek_ms'])] ??= []).add(n);
    }
    for (final h in highlights) {
      final i = passageAt(rows, h['focus_ms']);
      (marks[i] ??= []).add(h);
      if (i >= 0 && h['scope'] == 'paragraph') {
        paragraphs.add(rows[i]['paragraph']);
      }
    }
  }
}
