import 'dart:io';

import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/providers.dart';
import '../../data/models.dart';
import '../../l10n/strings.dart';
import '../../ui/widgets.dart';
import 'capture_service.dart';

/// The big "+" action (spec §9.1): scan, photo, gallery, screenshot import, quick add, manual.
Future<void> showCaptureSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _CaptureSheet(),
    );

class _CaptureSheet extends ConsumerWidget {
  const _CaptureSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final router = GoRouter.of(context);
    final messenger = ScaffoldMessenger.of(context);

    Future<void> submit(List<File> files, String kind) async {
      if (files.isEmpty) return;
      final r = await ref.read(captureServiceProvider.notifier).capture(files, kind: kind);
      if (r.outcome == CaptureOutcome.uploaded) {
        router.push('/review/${r.receiptId}');
      } else {
        messenger.showSnackBar(SnackBar(content: Text(s.savedOffline)));
      }
    }

    Future<void> run(Future<void> Function() action) async {
      Navigator.pop(context);
      try {
        await action();
      } catch (e) {
        messenger.showSnackBar(SnackBar(content: Text('$e')));
      }
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Expanded(
              child: _BigAction(
                icon: Icons.document_scanner_outlined,
                label: s.scanReceipt,
                primary: true,
                onTap: () => run(() async {
                  final res = await CunningDocumentScanner.scanDocuments(noOfPages: 5);
                  await submit([for (final p in res?.images ?? const <String>[]) File(p)], 'receipt');
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _BigAction(
                icon: Icons.edit_note,
                label: s.quickAdd,
                onTap: () => run(() async => router.push('/quick-add')),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(s.takePhoto),
            onTap: () => run(() async {
              final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 2400);
              if (x != null) await submit([File(x.path)], 'receipt');
            }),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(s.receiptFromGallery),
            onTap: () => run(() async {
              final xs = await ImagePicker().pickMultiImage(limit: 5, maxWidth: 2400);
              await submit([for (final x in xs) File(x.path)], 'receipt');
            }),
          ),
          ListTile(
            leading: const Icon(Icons.phone_android),
            title: Text(s.importScreenshot),
            subtitle: Text(s.importScreenshotHint),
            onTap: () => run(() async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery);
              if (x != null) await submit([File(x.path)], 'screenshot');
            }),
          ),
          ListTile(
            leading: const Icon(Icons.keyboard_outlined),
            title: Text(s.manualEntry),
            onTap: () => run(() async => router.push('/edit?type=${TxType.expense.name}')),
          ),
        ]),
      ),
    );
  }
}

class _BigAction extends StatelessWidget {
  const _BigAction({required this.icon, required this.label, required this.onTap, this.primary = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Material(
      color: primary ? c.primaryContainer : c.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(children: [
            Icon(icon, size: 32, color: primary ? c.onPrimaryContainer : c.onSecondaryContainer),
            const SizedBox(height: 8),
            Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: primary ? c.onPrimaryContainer : c.onSecondaryContainer)),
          ]),
        ),
      ),
    );
  }
}

/// Shown on Home when captures were uploaded but not yet reviewed.
class PendingReviewsBanner extends ConsumerWidget {
  const PendingReviewsBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final pending = ref.watch(pendingReceiptsProvider).value ?? const [];
    if (pending.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      color: Theme.of(context).colorScheme.tertiaryContainer,
      child: ListTile(
        leading: const Icon(Icons.fact_check_outlined),
        title: Text(s.pendingReviews(pending.length)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => context.push('/review/${pending.first.id}'),
      ),
    );
  }
}

/// Shown on Home when captures are waiting for a connection.
class PendingCapturesBanner extends ConsumerWidget {
  const PendingCapturesBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = S.of(context);
    final queue = ref.watch(captureServiceProvider);
    if (queue.isEmpty) return const SizedBox.shrink();
    return MaterialBanner(
      leading: const Icon(Icons.cloud_upload_outlined),
      content: Text(s.pendingCaptures(queue.length)),
      actions: [
        TextButton(
          onPressed: () async {
            final done = await ref.read(captureServiceProvider.notifier).flush();
            if (!context.mounted) return;
            if (done.isEmpty) {
              showSnack(context, s.stillOffline);
            } else {
              context.push('/review/${done.first}');
            }
          },
          child: Text(s.retry),
        ),
      ],
    );
  }
}
