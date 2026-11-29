import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/file_formatters.dart';
import '../../domain/entities/document_item.dart';
import '../providers/document_providers.dart';

Future<void> showShareDocumentSheet(
  BuildContext context,
  DocumentItem document,
) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => ShareDocumentSheet(document: document),
  );
}

class ShareDocumentSheet extends ConsumerStatefulWidget {
  const ShareDocumentSheet({
    super.key,
    required this.document,
  });

  final DocumentItem document;

  @override
  ConsumerState<ShareDocumentSheet> createState() => _ShareDocumentSheetState();
}

class _ShareDocumentSheetState extends ConsumerState<ShareDocumentSheet> {
  ShareTarget? _sharingTarget;

  Future<void> _dispatchShare(ShareTarget target) async {
    if (_sharingTarget != null) return;
    setState(() => _sharingTarget = target);

    final result = await ref.read(shareDocumentUseCaseProvider).call(
          document: widget.document,
          target: target,
          fallbackToChooser: target == ShareTarget.system,
        );

    if (!mounted) return;
    setState(() => _sharingTarget = null);

    result.fold(
      onSuccess: (outcome) {
        if (outcome.status == ShareDispatchStatus.launched) {
          Navigator.of(context).pop();
          return;
        }
        if (outcome.status == ShareDispatchStatus.notInstalled) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${target.displayName} is not installed. Opening system share options...',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
          _dispatchShare(ShareTarget.system);
        }
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failure.message),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final targetsAsync = ref.watch(shareTargetsProvider);
    final availability = targetsAsync.value ?? const <ShareTarget, bool>{};
    final isPdf = widget.document.kind.isPdf;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isPdf
                      ? AppTheme.pdfCrimson.withValues(alpha: 0.12)
                      : AppTheme.wordBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Text(
                  widget.document.kind.badgeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: isPdf ? AppTheme.pdfCrimson : AppTheme.wordBlue,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.document.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Send original ${widget.document.kind.badgeLabel} file • ${FileFormatters.formatBytes(widget.document.sizeBytes)}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Share directly to',
            style: theme.textTheme.labelLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _ShareDestinationTile(
                  label: 'WhatsApp',
                  icon: Icons.chat_rounded,
                  brandColor: AppTheme.whatsAppGreen,
                  available: availability[ShareTarget.whatsapp] ?? true,
                  isBusy: _sharingTarget == ShareTarget.whatsapp,
                  onTap: () => _dispatchShare(ShareTarget.whatsapp),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShareDestinationTile(
                  label: 'Messenger',
                  icon: Icons.bolt_rounded,
                  brandColor: AppTheme.messengerBlue,
                  available: availability[ShareTarget.messenger] ?? true,
                  isBusy: _sharingTarget == ShareTarget.messenger,
                  onTap: () => _dispatchShare(ShareTarget.messenger),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShareDestinationTile(
                  label: 'Telegram',
                  icon: Icons.send_rounded,
                  brandColor: AppTheme.telegramSky,
                  available: availability[ShareTarget.telegram] ?? true,
                  isBusy: _sharingTarget == ShareTarget.telegram,
                  onTap: () => _dispatchShare(ShareTarget.telegram),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ShareDestinationTile(
                  label: 'More',
                  icon: Icons.ios_share_rounded,
                  brandColor: theme.colorScheme.primary,
                  available: true,
                  isBusy: _sharingTarget == ShareTarget.system,
                  onTap: () => _dispatchShare(ShareTarget.system),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShareDestinationTile extends StatelessWidget {
  const _ShareDestinationTile({
    required this.label,
    required this.icon,
    required this.brandColor,
    required this.available,
    required this.isBusy,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color brandColor;
  final bool available;
  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: available
                      ? brandColor.withValues(alpha: 0.14)
                      : theme.colorScheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: isBusy
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: brandColor,
                        ),
                      )
                    : Icon(
                        icon,
                        color: available
                            ? brandColor
                            : theme.colorScheme.onSurfaceVariant,
                        size: 24,
                      ),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

