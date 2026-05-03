import 'package:eventbookingapp/models/host_conversation.dart';
import 'package:eventbookingapp/pages/host_chat_page.dart';
import 'package:eventbookingapp/services/host_message_service.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Guest inbox: threads with hosts (Airbnb-style Messages tab).
class MessagesInboxPage extends StatefulWidget {
  const MessagesInboxPage({super.key});

  @override
  State<MessagesInboxPage> createState() => _MessagesInboxPageState();
}

class _MessagesInboxPageState extends State<MessagesInboxPage> {
  final _service = HostMessageService();
  final _searchController = TextEditingController();
  bool _searchVisible = false;
  bool _showArchivedOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<HostConversationSummary> _filterForGuest(
    List<HostConversationSummary> raw,
  ) {
    final archivedMatch = _showArchivedOnly
        ? raw.where((c) => c.guestArchived)
        : raw.where((c) => !c.guestArchived);
    var list = archivedMatch.toList();
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((c) {
      return c.hostName.toLowerCase().contains(q) ||
          c.hallName.toLowerCase().contains(q) ||
          c.lastMessage.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final colorScheme = Theme.of(context).colorScheme;
    if (user == null) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: SafeArea(
          child: Center(
            child: Text(
              'Sign in to see messages.',
              style: TextStyle(color: colorScheme.onSurfaceVariant),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    'Messages',
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    iconSize: 22,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    tooltip: _showArchivedOnly
                        ? 'Show active conversations'
                        : 'Archived',
                    onPressed: () {
                      setState(() {
                        _showArchivedOnly = !_showArchivedOnly;
                      });
                    },
                    icon: Icon(
                      _showArchivedOnly
                          ? Icons.inbox_outlined
                          : Icons.archive_outlined,
                      color: _showArchivedOnly
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    iconSize: 22,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    tooltip: 'Search',
                    onPressed: () {
                      setState(() {
                        _searchVisible = !_searchVisible;
                        if (!_searchVisible) {
                          _searchController.clear();
                        }
                      });
                    },
                    icon: Icon(
                      Icons.search,
                      color: _searchVisible
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
            if (_searchVisible)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'Search by host, hall, or message…',
                    isDense: true,
                    filled: true,
                    fillColor: colorScheme.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear, size: 20),
                            onPressed: () {
                              setState(() {
                                _searchController.clear();
                              });
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            Expanded(
              child: StreamBuilder<List<HostConversationSummary>>(
                stream: _service.guestConversationsStream(user.uid),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Could not load conversations.\n${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return Center(
                      child: CircularProgressIndicator(
                        color: colorScheme.primary,
                      ),
                    );
                  }
                  final filtered = _filterForGuest(snapshot.data!);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _showArchivedOnly
                              ? 'No archived conversations.'
                              : _searchController.text.trim().isEmpty
                                  ? 'No messages yet.'
                                  : 'No matches for your search.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final c = filtered[index];
                      return _ConversationTile(
                        summary: c,
                        onTap: () {
                          Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => HostChatPage(
                                conversationId: c.id,
                                threadTitle: c.hostName,
                                threadSubtitle: c.hallName,
                                viewerIsGuest: true,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  const _ConversationTile({
    required this.summary,
    required this.onTap,
  });

  final HostConversationSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final time = summary.lastMessageAt != null
        ? DateFormat.MMMd().add_jm().format(summary.lastMessageAt!.toLocal())
        : '';
    return Material(
      color: colorScheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              _ConversationAvatar(
                userId: summary.hostId,
                imageUrl: summary.hostImageUrl,
                displayName: summary.hostName,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VerifiedNameText(
                      name: summary.hostName,
                      verificationLevel: summary.hostVerificationLevel,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.hallName,
                      style: TextStyle(
                        fontSize: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (summary.lastMessage.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        summary.lastMessage,
                        style: TextStyle(
                          fontSize: 14,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (time.isNotEmpty)
                Text(
                  time,
                  style: TextStyle(
                      fontSize: 11, color: colorScheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConversationAvatar extends StatelessWidget {
  const _ConversationAvatar({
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
        backgroundImage: NetworkImage(imageUrl),
        backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.75),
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
        final fallback =
            displayName.isNotEmpty ? displayName[0].toUpperCase() : 'U';
        final remoteImage = snapshot.data?.data()?['Image']?.toString() ?? '';

        return CircleAvatar(
          backgroundColor: colorScheme.primaryContainer.withValues(alpha: 0.75),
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
