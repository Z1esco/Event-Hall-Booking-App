import 'package:eventbookingapp/models/host_conversation.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/pages/public_user_profile_page.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/host_message_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Chat thread for guest ↔ host inquiries about a hall.
class HostChatPage extends StatefulWidget {
  const HostChatPage({
    super.key,
    required this.conversationId,

    /// Other party (host name for guests, guest name for hosts).
    required this.threadTitle,

    /// Usually the hall name.
    required this.threadSubtitle,

    /// Guest Messages tab vs host Inquiries — controls which archive flag is used.
    this.viewerIsGuest = true,
  });

  final String conversationId;
  final String threadTitle;
  final String threadSubtitle;
  final bool viewerIsGuest;

  @override
  State<HostChatPage> createState() => _HostChatPageState();
}

class _HostChatPageState extends State<HostChatPage> {
  final _service = HostMessageService();
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  bool _sending = false;
  bool _archiving = false;
  bool _deletingConversation = false;

  String _guessGuestIdFromConversationId() {
    final parts = widget.conversationId.split('__');
    if (parts.length >= 3) return parts.first;
    return '';
  }

  Future<void> _openPublicProfile({
    required String userId,
    required String name,
  }) async {
    if (userId.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => PublicUserProfilePage(
          userId: userId,
          displayName: name,
        ),
      ),
    );
  }

  Future<void> _openHallDetails(HostChatMessage message) async {
    final hallId = message.hallId ?? '';
    if (hallId.isEmpty) return;

    try {
      final hallDoc = await FirebaseFirestore.instance
          .collection('HallList')
          .doc(hallId)
          .get();
      if (!hallDoc.exists) return;

      final data = hallDoc.data() ?? <String, dynamic>{};
      final hallName = (data['name'] ?? message.hallName ?? 'Hall').toString();
      final hallLocation = (data['location'] ?? '').toString();
      final hallImage = (data['image'] ?? message.hallImage ?? '').toString();
      final hallDetail = (data['detail'] ?? '').toString();
      final hallPrice = (data['price'] ?? data['pricePerDay'] ?? '').toString();
      final dateValue = (message.requestedDate ?? '').isNotEmpty
          ? message.requestedDate!
          : (message.requestedEndDate ?? '');

      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => DetailPage(
            date: dateValue.isNotEmpty
                ? dateValue
                : DateFormat('yyyy-MM-dd').format(DateTime.now()),
            detail: hallDetail,
            image: hallImage,
            location: hallLocation,
            name: hallName,
            price: hallPrice,
            hallDocId: hallId,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _toggleArchive(bool currentlyArchived) async {
    if (_archiving) return;
    setState(() => _archiving = true);
    try {
      if (widget.viewerIsGuest) {
        await _service.setGuestArchived(
          widget.conversationId,
          !currentlyArchived,
        );
      } else {
        await _service.setHostArchived(
          widget.conversationId,
          !currentlyArchived,
        );
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              currentlyArchived
                  ? 'Conversation moved to inbox.'
                  : 'Conversation archived.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _archiving = false);
    }
  }

  Future<void> _send() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final text = _textController.text.trim();
    if (text.isEmpty || _sending) return;

    setState(() => _sending = true);
    try {
      await _service.sendMessage(
        conversationId: widget.conversationId,
        senderId: user.uid,
        text: text,
      );
      _textController.clear();
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteConversation() async {
    if (_deletingConversation) return;
    setState(() => _deletingConversation = true);
    try {
      await _service.deleteConversation(widget.conversationId);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingConversation = false);
    }
  }

  Future<void> _confirmDeleteConversation() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: const Text(
            'This will permanently remove this conversation and all its messages.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _deleteConversation();
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        foregroundColor: colorScheme.onSurface,
        title: StreamBuilder<HostConversationSummary?>(
          stream: _service.conversationSummaryStream(widget.conversationId),
          builder: (context, snap) {
            final summary = snap.data;
            final fallbackGuestId = _guessGuestIdFromConversationId();
            final otherUserId = widget.viewerIsGuest
                ? (summary?.hostId ?? '')
                : (summary?.guestId.isNotEmpty == true
                    ? summary!.guestId
                    : fallbackGuestId);
            final otherName = widget.viewerIsGuest
                ? (summary?.hostName ?? widget.threadTitle)
                : (summary?.guestName ?? widget.threadTitle);
            final otherImageFromConversation = widget.viewerIsGuest
                ? (summary?.hostImageUrl ?? '')
                : (summary?.guestImageUrl ?? '');

            return InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: otherUserId.isEmpty
                  ? null
                  : () => _openPublicProfile(
                        userId: otherUserId,
                        name: otherName,
                      ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    _ChatHeaderAvatar(
                      userId: otherUserId,
                      imageUrl: otherImageFromConversation,
                      displayName: otherName,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            otherName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            widget.threadSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        actions: [
          IconButton(
            tooltip: 'Delete conversation',
            onPressed: _deletingConversation
                ? null
                : _confirmDeleteConversation,
            icon: _deletingConversation
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    Icons.delete_outline,
                    color: colorScheme.error,
                    size: 22,
                  ),
          ),
          StreamBuilder<HostConversationSummary?>(
            stream: _service.conversationSummaryStream(widget.conversationId),
            builder: (context, snap) {
              final archived = widget.viewerIsGuest
                  ? (snap.data?.guestArchived ?? false)
                  : (snap.data?.hostArchived ?? false);
              return IconButton(
                tooltip: archived ? 'Unarchive' : 'Archive',
                onPressed: _archiving ? null : () => _toggleArchive(archived),
                icon: _archiving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        archived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        color: colorScheme.onSurfaceVariant,
                        size: 22,
                      ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<HostChatMessage>>(
              stream: _service.messagesStream(widget.conversationId),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Could not load messages. ${snapshot.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return Center(
                    child:
                        CircularProgressIndicator(color: colorScheme.primary),
                  );
                }
                final messages = snapshot.data!;
                if (messages.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No messages yet.\nAsk about availability, capacity, or anything else.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  );
                }
                WidgetsBinding.instance
                    .addPostFrameCallback((_) => _scrollToBottom());
                return ListView.builder(
                  controller: _scrollController,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    final mine = m.senderId == uid;
                    final time = m.createdAt != null
                        ? DateFormat.jm().format(m.createdAt!.toLocal())
                        : '';
                    final bool isDecisionCard = m.type == 'booking_decision';
                    final bool isRequestCard = m.type == 'booking_request';
                    final bool isReceiptCard = m.type == 'booking_receipt';

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final double maxBubbleWidth =
                            constraints.maxWidth * (mine ? 0.72 : 0.82);

                        final bubble = (isDecisionCard ||
                                isRequestCard ||
                                isReceiptCard)
                            ? _buildBookingTemplateCard(
                                message: m,
                                mine: mine,
                                colorScheme: colorScheme,
                                maxBubbleWidth: maxBubbleWidth,
                              )
                            : Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                constraints: BoxConstraints(
                                  maxWidth: maxBubbleWidth,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? colorScheme.primary
                                      : colorScheme.surfaceContainerLowest,
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(16),
                                    topRight: const Radius.circular(16),
                                    bottomLeft: Radius.circular(mine ? 16 : 4),
                                    bottomRight: Radius.circular(mine ? 4 : 16),
                                  ),
                                  border: mine
                                      ? null
                                      : Border.all(
                                          color: colorScheme.outlineVariant),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.text,
                                      style: TextStyle(
                                        color: mine
                                            ? colorScheme.onPrimary
                                            : colorScheme.onSurface,
                                        fontSize: 15,
                                        height: 1.35,
                                      ),
                                    ),
                                    if (time.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        time,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: mine
                                              ? colorScheme.onPrimary
                                                  .withValues(alpha: 0.78)
                                              : colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              );

                        return Align(
                          alignment: mine
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: bubble,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          Container(
            padding: EdgeInsets.fromLTRB(
              12,
              8,
              12,
              8 + MediaQuery.of(context).padding.bottom,
            ),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLowest,
              border:
                  Border(top: BorderSide(color: colorScheme.outlineVariant)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Message your host…',
                      filled: true,
                      fillColor: colorScheme.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                  ),
                  onPressed: _sending ? null : _send,
                  icon: _sending
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingTemplateCard({
    required HostChatMessage message,
    required bool mine,
    required ColorScheme colorScheme,
    required double maxBubbleWidth,
  }) {
    final bool isRequest = message.type == 'booking_request';
    final bool isReceipt = message.type == 'booking_receipt';
    final bool approved = message.bookingStatus == 'approved';
    final Color accent = isReceipt
        ? Colors.green
        : (isRequest ? Colors.blue : (approved ? Colors.green : Colors.red));
    final String headline = isReceipt
        ? 'Booking Confirmed'
        : (isRequest
            ? 'Booking requested'
            : (approved ? 'Booking accepted' : 'Booking rejected'));
    final IconData headerIcon = isReceipt
        ? Icons.verified
        : (isRequest
            ? Icons.event_available
            : (approved ? Icons.check_circle : Icons.cancel));
    final String hallTitle =
        (message.hallName != null && message.hallName!.isNotEmpty)
            ? message.hallName!
            : widget.threadSubtitle;
    final String dateLabel = message.requestedDate != null &&
            message.requestedDate!.isNotEmpty &&
            message.requestedEndDate != null &&
            message.requestedEndDate!.isNotEmpty &&
            message.requestedEndDate != message.requestedDate
        ? '${message.requestedDate} - ${message.requestedEndDate}'
        : (message.requestedDate ?? '');

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _openHallDetails(message),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        constraints: BoxConstraints(
          maxWidth: maxBubbleWidth,
        ),
        decoration: BoxDecoration(
          color: mine
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header with icon and status
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Icon(headerIcon, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    headline,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Hall name
                  Text(
                    hallTitle,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if ((message.hallImage ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        message.hallImage!,
                        height: 96,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                  if (dateLabel.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Date: $dateLabel',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  if (message.totalAmount != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Amount: RM ${message.totalAmount!.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  // Receipt-specific: verification ID
                  if (isReceipt && message.verificationId != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.verified_user,
                                  size: 14, color: Colors.green.shade700),
                              const SizedBox(width: 6),
                              Text(
                                'Verification ID',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            message.verificationId!,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                              color: Colors.green.shade900,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  // Receipt-specific: payment details
                  if (isReceipt) ...[
                    if (message.paymentMethod != null ||
                        message.bankName != null) ...[
                      const SizedBox(height: 8),
                      if (message.paymentMethod != null &&
                          message.bankName != null) ...[
                        // Both present: wrap in Flex to avoid overflow
                        Row(
                          children: [
                            Flexible(
                              child: Row(
                                children: [
                                  Icon(Icons.payment,
                                      size: 14,
                                      color: colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      message.paymentMethod!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Row(
                                children: [
                                  Icon(Icons.account_balance,
                                      size: 14,
                                      color: colorScheme.onSurfaceVariant),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      message.bankName!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        // Only one present: simple row with Flexible
                        Row(
                          children: [
                            Icon(
                              message.paymentMethod != null
                                  ? Icons.payment
                                  : Icons.account_balance,
                              size: 14,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                message.paymentMethod ?? message.bankName ?? '',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                    const SizedBox(height: 8),
                  ],
                  // Message text
                  Text(
                    message.text,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 14,
                      height: 1.35,
                    ),
                  ),
                  if ((message.reason ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Reason: ${message.reason!.trim()}',
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatHeaderAvatar extends StatelessWidget {
  const _ChatHeaderAvatar({
    required this.userId,
    required this.imageUrl,
    required this.displayName,
  });

  final String userId;
  final String imageUrl;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (imageUrl.isNotEmpty) {
      return CircleAvatar(
        radius: 18,
        backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.8),
        backgroundImage: NetworkImage(imageUrl),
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
        final fallback =
            displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';

        return CircleAvatar(
          radius: 18,
          backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.8),
          backgroundImage:
              remoteImage.isNotEmpty ? NetworkImage(remoteImage) : null,
          child: remoteImage.isNotEmpty
              ? null
              : Text(
                  fallback,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
        );
      },
    );
  }
}
