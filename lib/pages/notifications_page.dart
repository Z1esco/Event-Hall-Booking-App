import 'package:eventbookingapp/services/user_notifications_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final UserNotificationsService _notificationsService =
      UserNotificationsService();

  Set<String> _readIds = <String>{};
  bool _loadingReadIds = true;

  @override
  void initState() {
    super.initState();
    _loadReadIds();
  }

  Future<void> _loadReadIds() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      if (mounted) {
        setState(() {
          _readIds = <String>{};
          _loadingReadIds = false;
        });
      }
      return;
    }

    final ids = await _notificationsService.getReadNotificationIds(uid);
    if (mounted) {
      setState(() {
        _readIds = ids;
        _loadingReadIds = false;
      });
    }
  }

  Future<void> _markAsRead(String uid, String notificationId) async {
    if (_readIds.contains(notificationId)) return;
    await _notificationsService.markAsRead(uid, notificationId);
    if (mounted) {
      setState(() {
        _readIds = {..._readIds, notificationId};
      });
    }
  }

  Future<void> _markAllAsRead(
      String uid, List<UserNotificationItem> items) async {
    final unreadIds = items
        .where((item) => !_readIds.contains(item.id))
        .map((item) => item.id)
        .toList();
    if (unreadIds.isEmpty) return;
    await _notificationsService.markAllAsRead(uid, unreadIds);
    if (mounted) {
      setState(() {
        _readIds = {..._readIds, ...unreadIds};
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final colorScheme = Theme.of(context).colorScheme;

    if (uid == null || uid.isEmpty) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: Center(
          child: Text(
            'Sign in to view notifications',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        title: const Text('Notifications'),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (!_loadingReadIds)
            StreamBuilder<List<UserNotificationItem>>(
              stream: _notificationsService.notificationsStream(uid),
              builder: (context, snapshot) {
                final items = snapshot.data ?? const <UserNotificationItem>[];
                final hasUnread =
                    items.any((item) => !_readIds.contains(item.id));
                if (!hasUnread) {
                  return const SizedBox.shrink();
                }
                return TextButton(
                  onPressed: () => _markAllAsRead(uid, items),
                  child: const Text('Mark all read'),
                );
              },
            ),
        ],
      ),
      body: StreamBuilder<List<UserNotificationItem>>(
        stream: _notificationsService.notificationsStream(uid),
        builder: (context, snapshot) {
          if (_loadingReadIds) {
            return const _LoadingState();
          }

          if (snapshot.hasError) {
            return _ErrorState(
              message: 'Unable to load notifications right now.',
              iconColor: colorScheme.error,
            );
          }

          if (!snapshot.hasData) {
            return const _LoadingState();
          }

          final items = snapshot.data!;
          if (items.isEmpty) {
            return _EmptyState(textColor: colorScheme.onSurfaceVariant);
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final isRead = _readIds.contains(item.id);
              return _NotificationCard(
                item: item,
                isRead: isRead,
                onTap: () => _markAsRead(uid, item.id),
              );
            },
          );
        },
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.isRead,
    required this.onTap,
  });

  final UserNotificationItem item;
  final bool isRead;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: isRead
          ? colorScheme.surfaceContainerLowest
          : colorScheme.primary.withValues(alpha: 0.06),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isRead ? colorScheme.outlineVariant : colorScheme.primary,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: item.iconColor.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, color: item.iconColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              color: colorScheme.onSurface,
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.message,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatTimestamp(item.timestamp),
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatTimestamp(DateTime dateTime) {
    final local = dateTime.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.textColor});

  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.notifications_none_rounded, size: 64, color: textColor),
            const SizedBox(height: 10),
            Text(
              'No notifications yet',
              style: TextStyle(
                color: textColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.iconColor});

  final String message;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 40, color: iconColor),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}
