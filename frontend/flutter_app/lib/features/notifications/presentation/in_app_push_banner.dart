import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme_extension.dart';
import '../application/push_message_handler.dart';

/// Overlay banner shown at the top of the app when a foreground FCM message arrives.
/// Tapping the banner dismisses it and opens the resolved deep link.
class InAppPushBannerHost extends ConsumerWidget {
  const InAppPushBannerHost({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banner = ref.watch(foregroundPushBannerProvider);
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Stack(
      children: [
        child,
        if (banner != null)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          ref
                              .read(foregroundPushBannerProvider.notifier)
                              .state = null;
                          unawaited(
                            ref
                                .read(pushMessageHandlerProvider)
                                .handleTapData(banner.payload.toDataMap()),
                          );
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Builder(
                          builder: (context) {
                            final event =
                                banner.payload.eventType?.toUpperCase().trim();
                            final isReopened =
                                event == 'TASK_REOPENED_FOR_VOLUNTEER';
                            final isAssigned =
                                event == 'TASK_ASSIGNED_TO_VOLUNTEER';
                            final accentColor = isReopened
                                ? appTheme.statusObjectionRaised
                                : (isAssigned
                                    ? appTheme.statusAssigned
                                    : theme.colorScheme.primary);
                            final bgTint = isReopened
                                ? appTheme.statusObjectionRaised
                                    .withOpacity(0.12)
                                : appTheme.primarySoft;
                            final bannerIcon = isReopened
                                ? Icons.replay_rounded
                                : (isAssigned
                                    ? Icons.assignment_ind_outlined
                                    : Icons.notifications_active_rounded);

                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: accentColor.withOpacity(0.45),
                                ),
                                boxShadow: appTheme.elevatedShadow,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 38,
                                    height: 38,
                                    decoration: BoxDecoration(
                                      color: bgTint,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      bannerIcon,
                                      color: accentColor,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          banner.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (banner.body.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            banner.body,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    // No `tooltip`: this host sits above the Navigator,
                                    // so there is no Overlay for a Tooltip to use.
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                      semanticLabel: 'Dismiss',
                                    ),
                                    onPressed: () {
                                      ref
                                          .read(
                                            foregroundPushBannerProvider
                                                .notifier,
                                          )
                                          .state = null;
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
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
