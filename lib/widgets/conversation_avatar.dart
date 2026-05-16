import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Shared avatar widget used in conversation tiles and chat headers.
///
/// Shows the user's profile image if available, otherwise falls back to
/// a Firestore lookup, and finally to a text initial.
///
/// Previously duplicated as private `_ConversationAvatar` in
/// [MessagesInboxPage], [HostInboxPage], and as `_ChatHeaderAvatar` in
/// [HostChatPage].
class ConversationAvatar extends StatelessWidget {
  const ConversationAvatar({
    super.key,
    required this.userId,
    required this.imageUrl,
    required this.displayName,
    this.radius,
    this.fallbackInitial,
    this.backgroundColor,
  });

  final String userId;
  final String imageUrl;
  final String displayName;

  /// Custom radius. Defaults to the standard `CircleAvatar` default (~20).
  final double? radius;

  /// Override for the fallback initial letter (e.g. 'G' for guest, 'U' for user).
  final String? fallbackInitial;

  /// Override for the background colour.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = backgroundColor ??
        colorScheme.primaryContainer.withValues(alpha: 0.75);
    final String initial = fallbackInitial ??
        (displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U');

    if (imageUrl.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundImage: NetworkImage(imageUrl),
        backgroundColor: bgColor,
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: userId.isEmpty
          ? null
          : FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .snapshots(),
      builder: (context, snapshot) {
        final remoteImage = snapshot.data?.data()?['Image']?.toString() ?? '';

        return CircleAvatar(
          radius: radius,
          backgroundColor: bgColor,
          backgroundImage:
              remoteImage.isNotEmpty ? NetworkImage(remoteImage) : null,
          child: remoteImage.isNotEmpty
              ? null
              : Text(
                  initial,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: backgroundColor != null
                        ? AppColors.primary
                        : colorScheme.onPrimaryContainer,
                  ),
                ),
        );
      },
    );
  }
}
