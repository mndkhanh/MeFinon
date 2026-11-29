import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/providers.dart';
import '../../data/ai_service.dart';

/// One captured image set waiting to be uploaded (offline capture, F-CAP-9).
class QueuedCapture {
  QueuedCapture({required this.id, required this.kind, required this.pages, required this.createdAt, this.lastError});
  final String id;
  final String kind; // receipt | screenshot
  final List<File> pages;
  final DateTime createdAt;
  final String? lastError;
}

enum CaptureOutcome { uploaded, queued }

/// Uploads captures and starts extraction. If the device is offline, the images are kept in a
/// local queue (app documents dir) and retried when connectivity returns.
class CaptureService extends Notifier<List<QueuedCapture>> {
  bool _flushing = false;

  @override
  List<QueuedCapture> build() {
    unawaited(_load());
    return const [];
  }

  AiService get _ai => ref.read(aiServiceProvider);

  Future<Directory> _root() async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/capture_queue/${ref.read(repoProvider).uid}');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  Future<void> _load() async {
    final root = await _root();
    final items = <QueuedCapture>[];
    for (final d in root.listSync().whereType<Directory>()) {
      final meta = File('${d.path}/meta.json');
      if (!meta.existsSync()) continue;
      try {
        final m = jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>;
        final pages = (m['pages'] as List).cast<String>().map((p) => File('${d.path}/$p')).where((f) => f.existsSync()).toList();
        if (pages.isEmpty) continue;
        items.add(QueuedCapture(
          id: d.uri.pathSegments.where((e) => e.isNotEmpty).last,
          kind: m['kind'] as String? ?? 'receipt',
          pages: pages,
          createdAt: DateTime.tryParse(m['createdAt'] as String? ?? '') ?? DateTime.now(),
          lastError: m['lastError'] as String?,
        ));
      } catch (e) {
        debugPrint('Bad queue entry ${d.path}: $e');
      }
    }
    items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    state = items;
  }

  /// Copies the files into the queue first (so nothing is lost), then tries to upload.
  /// Returns the receiptId when uploaded, or null when it was queued for later.
  Future<({CaptureOutcome outcome, String? receiptId})> capture(List<File> files, {required String kind}) async {
    final id = ref.read(repoProvider).newReceiptId();
    final dir = Directory('${(await _root()).path}/$id')..createSync(recursive: true);
    final names = <String>[];
    for (var i = 0; i < files.length && i < 5; i++) {
      final name = 'p$i.img';
      await files[i].copy('${dir.path}/$name');
      names.add(name);
    }
    File('${dir.path}/meta.json').writeAsStringSync(jsonEncode({'kind': kind, 'pages': names, 'createdAt': DateTime.now().toIso8601String()}));
    final item = QueuedCapture(id: id, kind: kind, pages: [for (final n in names) File('${dir.path}/$n')], createdAt: DateTime.now());
    state = [...state, item];
    final ok = await _process(item);
    return (outcome: ok ? CaptureOutcome.uploaded : CaptureOutcome.queued, receiptId: ok ? id : null);
  }

  /// Uploads + registers, then fires extraction without waiting (the review screen watches the doc).
  Future<bool> _process(QueuedCapture item) async {
    try {
      await _ai.uploadImages(item.pages, kind: item.kind, receiptId: item.id);
    } catch (e) {
      if (_isOffline(e)) {
        _setError(item, 'offline');
        return false;
      }
      _setError(item, '$e');
      return false;
    }
    await _remove(item);
    unawaited(startExtraction(item.id));
    return true;
  }

  /// Runs extraction; failures are recorded on the receipt doc by the function itself.
  Future<void> startExtraction(String receiptId) async {
    try {
      await _ai.extract(receiptId);
    } catch (e) {
      debugPrint('extract($receiptId) failed: ${describeFunctionsError(e)}');
    }
  }

  /// Retries every queued capture; returns the receiptIds that were uploaded.
  Future<List<String>> flush() async {
    if (_flushing) return const [];
    _flushing = true;
    final done = <String>[];
    try {
      for (final item in [...state]) {
        if (await _process(item)) done.add(item.id);
      }
    } finally {
      _flushing = false;
    }
    return done;
  }

  Future<void> discard(QueuedCapture item) => _remove(item);

  Future<void> _remove(QueuedCapture item) async {
    final dir = Directory('${(await _root()).path}/${item.id}');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    state = state.where((q) => q.id != item.id).toList();
  }

  void _setError(QueuedCapture item, String error) {
    unawaited(() async {
      final meta = File('${(await _root()).path}/${item.id}/meta.json');
      if (meta.existsSync()) {
        final m = jsonDecode(meta.readAsStringSync()) as Map<String, dynamic>..['lastError'] = error;
        meta.writeAsStringSync(jsonEncode(m));
      }
    }());
    state = [
      for (final q in state)
        q.id == item.id ? QueuedCapture(id: q.id, kind: q.kind, pages: q.pages, createdAt: q.createdAt, lastError: error) : q,
    ];
  }

  static bool _isOffline(Object e) {
    if (e is SocketException) return true;
    if (e is FirebaseFunctionsException) return e.code == 'unavailable';
    if (e is FirebaseException) {
      return const {'unavailable', 'retry-limit-exceeded', 'network-request-failed', 'unknown'}.contains(e.code);
    }
    return false;
  }
}

final captureServiceProvider = NotifierProvider<CaptureService, List<QueuedCapture>>(CaptureService.new);
