import 'package:eventbookingapp/models/host_conversation.dart';
import 'package:eventbookingapp/pages/host_chat_page.dart';
import 'package:eventbookingapp/services/host_message_service.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/widgets/verification_badge.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
import 'package:intl/intl.dart';

/// Host inbox: guest inquiries by hall.
class HostInboxPage extends StatefulWidget {
  const HostInboxPage({
    super.key,
    this.showBackButton = false,
  });

  final bool showBackButton;

  @override
  State<HostInboxPage> createState() => _HostInboxPageState();
}

class _HostInboxPageState extends State<HostInboxPage> {
  final _service = HostMessageService();
  final _searchController = TextEditingController();
  bool _searchVisible = false;
  bool _showArchivedOnly = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<HostConversationSummary> _filterForHost(
    List<HostConversationSummary> raw,
  ) {
    final archivedMatch = _showArchivedOnly
        ? raw.where((c) => c.hostArchived)
        : raw.where((c) => !c.hostArchived);
    var list = archivedMatch.toList();
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((c) {
      return c.guestName.toLowerCase().contains(q) ||
          c.hallName.toLowerCase().contains(q) ||
          c.lastMessage.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(child: Text('Sign in required.')),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  if (widget.showBackButton)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                    ),
                  const Text(
                    'Messages',
                    style: TextStyle(
                      color: Colors.black87,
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
                          ? AppColors.primary
                          : Colors.black54,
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
                      color:
                          _searchVisible ? AppColors.primary : Colors.black54,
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
                    hintText: 'Search by guest, hall, or message…',
                    isDense: true,
                    filled: true,
                    fillColor: Colors.grey.shade100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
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
                              setState(_searchController.clear);
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            Expanded(
              child: StreamBuilder<List<HostConversationSummary>>(
                stream: _service.hostInboxStream(user.uid),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'Could not load inquiries.\n${snapshot.error}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const SkeletonInboxList(count: 5);
                  }
                  final filtered = _filterForHost(snapshot.data!);
                  if (filtered.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          _showArchivedOnly
                              ? 'No archived conversations.'
                              : _searchController.text.trim().isEmpty
                                  ? 'When guests message you about a hall, conversations appear here.'
                                  : 'No matches for your search.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            height: 1.4,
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
                      final guestId = c.guestId.isNotEmpty
                          ? c.guestId
                          : (c.id.contains('__') ? c.id.split('__').first : '');
                      final time = c.lastMessageAt != null
                          ? DateFormat.MMMd()
                              .add_jm()
                              .format(c.lastMessageAt!.toLocal())
                          : '';
                      return Material(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () {
                            Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => HostChatPage(
                                  conversationId: c.id,
                                  threadTitle: c.guestName,
                                  threadSubtitle: c.hallName,
                                  viewerIsGuest: false,
                                ),
                              ),
                            );
                          },
                          borderRadius: BorderRadius.circular(14),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Row(
                              children: [
                                _ConversationAvatar(
                                  userId: guestId,
                                  imageUrl: c.guestImageUrl,
                                  displayName: c.guestName,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      VerifiedNameText(
                                        name: c.guestName,
                                        verificationLevel:
                                            c.guestVerificationLevel,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        c.hallName,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.grey.shade600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (c.lastMessage.isNotEmpty) ...[
                                        const SizedBox(height: 6),
                                        Text(
                                          c.lastMessage,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Colors.grey.shade700,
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
                                      fontSize: 11,
                                      color: Colors.grey.shade500,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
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
    if (imageUrl.isNotEmpty) {
      return CircleAvatar(
        backgroundImage: NetworkImage(imageUrl),
        backgroundColor: AppColors.surfaceMuted,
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
            displayName.isNotEmpty ? displayName[0].toUpperCase() : 'G';

        return CircleAvatar(
          backgroundColor: AppColors.surfaceMuted,
          backgroundImage:
              remoteImage.isNotEmpty ? NetworkImage(remoteImage) : null,
          child: remoteImage.isNotEmpty
              ? null
              : Text(
                  fallback,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
        );
      },
    );
  }
}
