import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'ledger_repository.dart';
import 'models.dart';

/// Calls the server-side AI flows (spec §6). Prompts and model keys never live in the app.
class AiService {
  AiService(this.functions, this.storage, this.repo);

  final FirebaseFunctions functions;
  final FirebaseStorage storage;
  final LedgerRepository repo;

  Map<String, dynamic> _map(Object? data) => Map<String, dynamic>.from(data as Map);

  /// Compresses (long edge 1600 px, JPEG q80), uploads and registers the image(s).
  /// Multi-page receipts upload every page; the first page is the primary image. Returns receiptId.
  Future<String> uploadImages(List<File> files, {required String kind, String? receiptId}) async {
    final id = receiptId ?? repo.newReceiptId();
    final paths = <String>[];
    for (var i = 0; i < files.length && i < 5; i++) {
      final bytes = await _compress(files[i]);
      final path = 'users/${repo.uid}/receipts/$id${i == 0 ? '' : '_p${i + 1}'}.jpg';
      await storage.ref(path).putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      paths.add(path);
    }
    await repo.createReceipt(id, storagePath: paths.first, extraPaths: paths.skip(1).toList(), kind: kind);
    return id;
  }

  Future<Uint8List> _compress(File file) async {
    try {
      final out = await FlutterImageCompress.compressWithFile(
        file.absolute.path,
        minWidth: 1600,
        minHeight: 1600,
        quality: 80,
        format: CompressFormat.jpeg,
      );
      if (out != null && out.isNotEmpty) return out;
    } catch (_) {
      // Fall through to the original bytes (e.g. unsupported format on this platform).
    }
    return file.readAsBytes();
  }

  Future<Extraction> extract(String receiptId) async {
    final res = await functions.httpsCallable('extractReceipt', options: HttpsCallableOptions(timeout: const Duration(seconds: 120)))
        .call<Object?>({'receiptId': receiptId});
    return Extraction.fromMap(_map(res.data));
  }

  Future<({Draft draft, List<String> warnings, String model, String promptVersion})> quickAdd(String text) async {
    final res = await functions.httpsCallable('parseQuickAdd').call<Object?>({'text': text});
    final m = _map(res.data);
    return (
      draft: Draft.fromMap(Map<String, dynamic>.from(m['draft'] as Map)),
      warnings: (m['warnings'] as List?)?.cast<String>() ?? const <String>[],
      model: m['model'] as String? ?? '',
      promptVersion: m['promptVersion'] as String? ?? '',
    );
  }

  Future<({String chatId, String reply, ChartSpec? chart})> ask(String message, {String? chatId}) async {
    final res = await functions.httpsCallable('askFinances', options: HttpsCallableOptions(timeout: const Duration(seconds: 120)))
        .call<Object?>({'message': message, 'chatId': ?chatId});
    final m = _map(res.data);
    return (chatId: m['chatId'] as String, reply: m['reply'] as String? ?? '', chart: ChartSpec.fromMap(m['chart']));
  }

  Future<void> generateDigestNow() => functions.httpsCallable('generateDigestNow').call<Object?>();

  Future<void> recomputeStats() =>
      functions.httpsCallable('recomputeStats', options: HttpsCallableOptions(timeout: const Duration(minutes: 5))).call<Object?>();

  Future<void> deleteMyData() =>
      functions.httpsCallable('deleteMyData', options: HttpsCallableOptions(timeout: const Duration(minutes: 9))).call<Object?>();

  Future<String> imageUrl(String storagePath) => storage.ref(storagePath).getDownloadURL();
}

/// Human-friendly message for a failed callable.
String describeFunctionsError(Object e) {
  if (e is FirebaseFunctionsException) {
    return switch (e.code) {
      'unauthenticated' => 'Please sign in again.',
      'permission-denied' => e.message ?? 'Not allowed.',
      'invalid-argument' => e.message ?? 'Invalid input.',
      'deadline-exceeded' => 'The AI took too long. Try again.',
      'unavailable' => 'You seem to be offline.',
      'resource-exhausted' => 'Too many requests. Wait a moment.',
      _ => e.message ?? 'Something went wrong.',
    };
  }
  return e.toString();
}
