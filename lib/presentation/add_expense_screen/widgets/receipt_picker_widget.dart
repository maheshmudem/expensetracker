import 'dart:typed_data';

import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/features/attachments/application/attachment_providers.dart';
import 'package:expensetracker/features/attachments/domain/attachment.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens a bottom sheet letting the user choose Camera or Gallery for a
/// receipt photo. Returns `null` if dismissed.
Future<ImageOrigin?> showReceiptSourceSheet(BuildContext context) {
  return showModalBottomSheet<ImageOrigin>(
    context: context,
    useRootNavigator: true,
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) {
      final colors = sheetContext.colors;
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Attach receipt',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                key: const Key('receipt_sheet_camera'),
                leading: Icon(Icons.camera_alt_outlined, color: colors.brand),
                title: Text(
                  'Take photo',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                onTap: () => Navigator.of(sheetContext).pop(ImageOrigin.camera),
              ),
              ListTile(
                key: const Key('receipt_sheet_gallery'),
                leading: Icon(
                  Icons.photo_library_outlined,
                  color: colors.brand,
                ),
                title: Text(
                  'Choose from gallery',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: colors.textPrimary,
                  ),
                ),
                onTap: () =>
                    Navigator.of(sheetContext).pop(ImageOrigin.gallery),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Receipt photo picker and thumbnail strip for the Add / Edit transaction
/// form.
class ReceiptPickerWidget extends ConsumerWidget {
  /// Creates the picker.
  const ReceiptPickerWidget({
    required this.pendingReceipts,
    required this.onAddPending,
    required this.onRemovePending,
    required this.onError,
    this.transactionId,
    super.key,
  });

  /// Id of the transaction being edited, or `null` when creating a new one.
  final String? transactionId;

  /// Receipts picked in this session and not yet written to the database.
  final List<PickedImage> pendingReceipts;

  /// Called when a new receipt photo is picked.
  final ValueChanged<PickedImage> onAddPending;

  /// Called when a pending receipt at an index should be removed.
  final ValueChanged<int> onRemovePending;

  /// Called with an error message when picking or deleting fails.
  final ValueChanged<String> onError;

  Future<void> _pick(WidgetRef ref, ImageOrigin origin) async {
    ref.read(hapticsProvider).selection();
    try {
      final picked = await ref.read(imageGatewayProvider).pick(origin);
      if (picked != null) {
        onAddPending(picked);
      }
    } on ImageTooLargeException {
      onError('Photo is too large (2 MB max).');
    }
  }

  Future<void> _deleteSaved(WidgetRef ref, Attachment attachment) async {
    ref.read(hapticsProvider).warning();
    final result = await ref
        .read(attachmentRepositoryProvider)
        .delete(attachment.id);
    final failure = result.failureOrNull;
    if (failure != null) {
      onError(failure.message);
    }
  }

  void _openViewer(BuildContext context, Uint8List bytes) {
    final colors = context.colors;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: colors.scrim,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.broken_image_outlined,
                    size: 48,
                    color: colors.onBrand,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: IconButton.styleFrom(
                    backgroundColor: colors.surface.withValues(alpha: 0.85),
                  ),
                  icon: Icon(Icons.close_rounded, color: colors.textPrimary),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final id = transactionId;
    final saved = id == null
        ? const <Attachment>[]
        : (ref.watch(attachmentsProvider(id)).value ?? const <Attachment>[]);
    final hasThumbnails = saved.isNotEmpty || pendingReceipts.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('receipt_camera_btn'),
                  onPressed: () => _pick(ref, ImageOrigin.camera),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.outline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: Icon(
                    Icons.camera_alt_outlined,
                    size: 18,
                    color: colors.brand,
                  ),
                  label: Text(
                    'Camera',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('receipt_gallery_btn'),
                  onPressed: () => _pick(ref, ImageOrigin.gallery),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.textPrimary,
                    side: BorderSide(color: colors.outline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: Icon(
                    Icons.photo_library_outlined,
                    size: 18,
                    color: colors.brand,
                  ),
                  label: Text(
                    'Gallery',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (hasThumbnails) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 80,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final attachment in saved)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _ReceiptThumbnail(
                        key: Key('saved_receipt_${attachment.id}'),
                        bytes: attachment.bytes,
                        onTap: () => _openViewer(context, attachment.bytes),
                        onRemove: () => _deleteSaved(ref, attachment),
                      ),
                    ),
                  for (var i = 0; i < pendingReceipts.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: _ReceiptThumbnail(
                        key: Key('pending_receipt_$i'),
                        bytes: pendingReceipts[i].bytes,
                        onTap: () =>
                            _openViewer(context, pendingReceipts[i].bytes),
                        onRemove: () {
                          ref.read(hapticsProvider).selection();
                          onRemovePending(i);
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiptThumbnail extends StatelessWidget {
  const _ReceiptThumbnail({
    required this.bytes,
    required this.onTap,
    required this.onRemove,
    super.key,
  });

  final Uint8List bytes;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: colors.surfaceMuted,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outline),
            ),
            clipBehavior: Clip.antiAlias,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Icon(
                Icons.receipt_outlined,
                size: 28,
                color: colors.textSecondary,
              ),
            ),
          ),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: Material(
            color: colors.scrim,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onRemove,
              child: Tooltip(
                message: 'Remove receipt',
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: colors.onBrand,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
