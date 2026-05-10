import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:flutter/material.dart';

class PublicUserProfilePage extends StatelessWidget {
  const PublicUserProfilePage({
    super.key,
    required this.userId,
    required this.displayName,
  });

  final String userId;
  final String displayName;

  double? _asDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  String _safe(dynamic value, {String fallback = ''}) {
    final text = value?.toString() ?? fallback;
    return text.trim().isEmpty ? fallback : text;
  }

  String _firstNonEmpty(Map<String, dynamic> map, List<String> keys,
      {String fallback = ''}) {
    for (final key in keys) {
      final value = _safe(map[key]);
      if (value.isNotEmpty) return value;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .snapshots(),
        builder: (context, userSnap) {
          final userData = userSnap.data?.data() ?? const <String, dynamic>{};
          final profileName = _firstNonEmpty(
            userData,
            ['Name', 'name', 'Username', 'username'],
            fallback: displayName,
          );
          final profileImage = _firstNonEmpty(
            userData,
            ['Image', 'image', 'photoUrl'],
          );

          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                backgroundColor: colorScheme.surface,
                surfaceTintColor: Colors.transparent,
                title: const Text('Profile'),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colorScheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 30,
                          backgroundColor: colorScheme.primaryContainer
                              .withValues(alpha: 0.85),
                          backgroundImage: profileImage.isNotEmpty
                              ? NetworkImage(profileImage)
                              : null,
                          child: profileImage.isNotEmpty
                              ? null
                              : Text(
                                  profileName.isNotEmpty
                                      ? profileName[0].toUpperCase()
                                      : 'U',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onPrimaryContainer,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profileName,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Host overview and listings',
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                // Only show active halls on public profiles
                stream: FirebaseFirestore.instance
                    .collection('HallList')
                    .where('ownerId', isEqualTo: userId)
                    .where('isActive', isEqualTo: true)
                    .snapshots(),
                builder: (context, hallsSnap) {
                  if (hallsSnap.connectionState == ConnectionState.waiting) {
                    return const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: 24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    );
                  }

                  final halls = hallsSnap.data?.docs ?? [];
                  int ratingSources = 0;
                  double ratingTotal = 0;

                  final userRating = _asDouble(userData['averageRating']) ??
                      _asDouble(userData['rating']);
                  if (userRating != null && userRating > 0) {
                    ratingTotal += userRating;
                    ratingSources += 1;
                  }

                  for (final doc in halls) {
                    final m = doc.data();
                    final hallRating = _asDouble(m['averageRating']) ??
                        _asDouble(m['rating']) ??
                        _asDouble(m['stars']);
                    if (hallRating != null && hallRating > 0) {
                      ratingTotal += hallRating;
                      ratingSources += 1;
                    }
                  }

                  final ratingText = ratingSources > 0
                      ? (ratingTotal / ratingSources).toStringAsFixed(1)
                      : 'N/A';

                  return SliverList(
                    delegate: SliverChildListDelegate(
                      [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: _StatChip(
                                  label: 'Listings',
                                  value: halls.length.toString(),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _StatChip(
                                  label: 'Rating',
                                  value: ratingText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                          child: Text(
                            'Hall Listings',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (halls.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Text(
                              'No active hall listings yet.',
                              style: TextStyle(
                                  color: colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ...halls.map((doc) {
                          final m = doc.data();
                          final hallName = _firstNonEmpty(m, ['name', 'Name'],
                              fallback: 'Hall');
                          final location =
                              _firstNonEmpty(m, ['location', 'Location']);
                          final price = _firstNonEmpty(
                            m,
                            ['price', 'Price', 'pricePerDay'],
                            fallback: '0',
                          );
                          final detail =
                              _firstNonEmpty(m, ['detail', 'Detail']);
                          final image = _firstNonEmpty(
                            m,
                            ['image', 'Image'],
                            fallback: '',
                          );
                          final listingDate =
                              _firstNonEmpty(m, ['ListingDate'], fallback: '');

                          return Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                            child: Material(
                              color: colorScheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => DetailPage(
                                        date: listingDate,
                                        detail: detail,
                                        image: image,
                                        location: location,
                                        name: hallName,
                                        price: price,
                                        hallDocId: doc.id,
                                      ),
                                    ),
                                  );
                                },
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child: image.isNotEmpty
                                            ? Image.network(
                                                image,
                                                width: 84,
                                                height: 84,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    Container(
                                                  width: 84,
                                                  height: 84,
                                                  color: colorScheme
                                                      .surfaceContainerHigh,
                                                  child: const Icon(Icons
                                                      .image_not_supported_outlined),
                                                ),
                                              )
                                            : Container(
                                                width: 84,
                                                height: 84,
                                                color: colorScheme
                                                    .surfaceContainerHigh,
                                                child: const Icon(
                                                    Icons.home_work_outlined),
                                              ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              hallName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 16,
                                                color: colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              location,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 13,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Text(
                                              'From ₹$price',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w700,
                                                color: colorScheme.primary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right_rounded),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                        const SizedBox(height: 20),
                      ],
                    ),
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
