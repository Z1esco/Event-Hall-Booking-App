import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/host_chat_page.dart';
import 'package:eventbookingapp/pages/request_booking.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/host_message_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
import 'package:eventbookingapp/pages/my_requests.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class DetailPage extends StatefulWidget {
  final String image;
  final String name;
  final String location;
  final String date; // This is expected to be a String, e.g., "YYYY-MM-DD"
  final String detail;
  final String price;
  final String hallDocId; // Firestore document ID for the hall

  const DetailPage({
    Key? key,
    required this.date,
    required this.detail,
    required this.image,
    required this.location,
    required this.name,
    required this.price,
    required this.hallDocId,
  }) : super(key: key);

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  int _totalAmount = 0;
  String? _userId;
  String? _hostId;
  String? _hostName;
  String? _hostImageUrl;
  int? _hallCapacity;
  bool _loadingHost = true;
  bool _hasActiveBooking = false;
  bool _checkingBooking = true;
  List<String> _galleryImages = [];
  List<String> _hallAmenities = [];
  int _currentImageIndex = 0;
  final PageController _imagePageController = PageController();

  @override
  void initState() {
    super.initState();
    try {
      _totalAmount = int.tryParse(widget.price) ?? 0;
    } catch (e) {
      _totalAmount = 0;
    }
    _galleryImages = widget.image.isNotEmpty ? [widget.image] : [];
    _loadUserData();
    _loadHallHost();
  }

  @override
  void dispose() {
    _imagePageController.dispose();
    super.dispose();
  }

  List<String> _extractGalleryImages(Map<String, dynamic> hallData) {
    final raw = hallData['images'] ?? hallData['Images'];
    if (raw is List) {
      final urls =
          raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      if (urls.isNotEmpty) return urls;
    }

    final fallback = (hallData['Image'] ?? hallData['image'])?.toString() ?? '';
    if (fallback.isNotEmpty) return [fallback];
    return _galleryImages;
  }

  List<String> _normalizeTextList(dynamic value) {
    if (value is! List) return const [];
    return value
        .map((entry) => entry.toString().trim())
        .where((entry) => entry.isNotEmpty)
        .toList();
  }

  Future<void> _loadUserData() async {
    final authUser = FirebaseAuth.instance.currentUser;
    _userId = authUser?.uid ?? await SharedpreferenceHelper().getUserId();
    if (mounted) {
      setState(() {});
    }
    await _checkActiveBooking();
  }

  Future<void> _checkActiveBooking() async {
    if (_userId == null) {
      if (mounted) setState(() => _checkingBooking = false);
      return;
    }
    try {
      final qs = await FirebaseFirestore.instance
          .collection('BookingRequests')
          .where('userId', isEqualTo: _userId)
          .where('hallId', isEqualTo: widget.hallDocId)
          .where('status', whereIn: ['pending', 'approved'])
          .get();
      if (mounted) {
        setState(() {
          _hasActiveBooking = qs.docs.isNotEmpty;
          _checkingBooking = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _checkingBooking = false);
    }
  }

  Future<void> _loadHallHost() async {
    try {
      final hallDoc = await FirebaseFirestore.instance
          .collection('HallList')
          .doc(widget.hallDocId)
          .get();
      if (!hallDoc.exists) {
        if (mounted) setState(() => _loadingHost = false);
        return;
      }
      final hallData = hallDoc.data() as Map<String, dynamic>;
      final gallery = _extractGalleryImages(hallData);
      final amenities = _normalizeTextList(hallData['amenities']);
      final capacityValue = (hallData['capacity'] as num?)?.toInt();
      final oid = hallData['ownerId']?.toString() ?? '';
      _hostId = oid;
      if (oid.isEmpty) {
        if (mounted) setState(() => _loadingHost = false);
        return;
      }
      final userDoc = await DatabaseMethods().getUserInfo(oid);
      var name = 'Host';
      if (userDoc != null && userDoc.exists) {
        final m = userDoc.data() as Map<String, dynamic>?;
        if (m != null && m['Name'] != null) {
          final raw = m['Name'].toString();
          try {
            name = EncryptionService().decrypt(raw);
          } catch (_) {
            name = raw;
          }
        }
        final rawImage = m?['Image']?.toString() ?? '';
        if (rawImage.isNotEmpty) {
          _hostImageUrl = rawImage;
        }
      }
      if (mounted) {
        setState(() {
          _galleryImages = gallery;
          _currentImageIndex = 0;
          _hallAmenities = amenities;
          _hallCapacity = capacityValue;
          _hostName = name;
          _loadingHost = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingHost = false);
    }
  }

  Future<void> _openMessageHost() async {
    final authUser = FirebaseAuth.instance.currentUser;
    final guestId = authUser?.uid ?? _userId;

    if (guestId == null || guestId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to message the host.')),
      );
      return;
    }
    if (_hostId == null || _hostId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Host information is not available.')),
      );
      return;
    }
    if (guestId == _hostId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This is your own listing.')),
      );
      return;
    }
    final guestName = await SharedpreferenceHelper().getUserName() ?? 'Guest';
    final guestImageUrl = await SharedpreferenceHelper().getUserImage() ?? '';
    try {
      final svc = HostMessageService();
      final id = await svc.ensureConversation(
        guestId: guestId,
        guestName: guestName,
        guestImageUrl: guestImageUrl,
        hostId: _hostId!,
        hallId: widget.hallDocId,
        hallName: widget.name,
        hostName: _hostName ?? 'Host',
        hostImageUrl: _hostImageUrl ?? '',
      );
      if (!mounted) return;
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => HostChatPage(
            conversationId: id,
            threadTitle: _hostName ?? 'Host',
            threadSubtitle: widget.name,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open chat: $e')),
        );
      }
    }
  }

  String get _displayDate {
    if (widget.date.isEmpty) {
      return "Availability varies";
    }
    try {
      DateTime parsedDate = DateTime.parse(widget.date);
      return DateFormat('MMM dd, yyyy').format(parsedDate);
    } catch (e) {
      return widget.date;
    }
  }

  String? _firstNumberMatch(String pattern, String text) {
    final match =
        RegExp(pattern, caseSensitive: false, multiLine: true).firstMatch(text);
    return match?.group(1);
  }

  Map<String, String> _extractDetailSections(String detail) {
    final safeDetail = detail.trim();
    if (safeDetail.isEmpty) return const {};

    final guest = _firstNumberMatch(
      r'guest[s]?\s*(?:number|no\.?)?\s*[:\-–]\s*([0-9]+)',
      safeDetail,
    );
    final toilet = _firstNumberMatch(
      r'(?:toilets?|toilet|wc|restrooms?)\s*(?:number|no\.?)?\s*[:\-–]\s*([0-9]+)',
      safeDetail,
    );
    final prayerHall = _firstNumberMatch(
      r'(?:prayer\s*hall|prayer)\s*(?:number|no\.?)?\s*[:\-–]\s*([0-9]+)',
      safeDetail,
    );

    final result = <String, String>{};
    if (guest != null) result['Guest Number'] = guest;
    if (toilet != null) result['Toilet Number'] = toilet;
    if (prayerHall != null) result['Prayer Hall Number'] = prayerHall;
    return result;
  }

  String _remainingDetailText(String detail) {
    // If the backend stores "Guest: X, Toilet: Y" in multiple lines,
    // we remove those keyword lines to avoid repeating values.
    final keywords = [
      'guest',
      'toilet',
      'prayer',
      'wc',
      'restroom',
      'restrooms'
    ];
    final lines = detail.split(RegExp(r'\r?\n'));
    final remaining = lines.where((line) {
      final lower = line.toLowerCase();
      return keywords.every((k) => !lower.contains(k));
    });
    return remaining.join('\n').trim();
  }

  List<String> _extractHighlights(String detail) {
    final safeDetail =
        detail.replaceAll('\r', '\n').replaceAll(RegExp(r'[•·]'), '\n').trim();
    if (safeDetail.isEmpty) return const [];

    final parts = safeDetail
        .split(RegExp(r'\n|(?<=[.!?])\s+'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .where((part) {
      final lower = part.toLowerCase();
      return !lower.contains('guest number') &&
          !lower.contains('toilet number') &&
          !lower.contains('prayer hall number');
    }).toList();

    return parts.take(4).toList();
  }

  Widget _buildInfoSection({
    required IconData icon,
    required String title,
    required String value,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 12.0),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary, size: 22),
          const SizedBox(width: 10.0),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.grey.shade800,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.0,
                  ),
                ),
                const SizedBox(height: 4.0),
                Text(
                  value,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.bold,
                    fontSize: 18.0,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  IconData _amenityIconFor(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('wifi') || lower.contains('internet')) {
      return Icons.wifi_rounded;
    }
    if (lower.contains('parking') || lower.contains('car park')) {
      return Icons.local_parking_rounded;
    }
    if (lower.contains('air') ||
        lower.contains('ac') ||
        lower.contains('cool')) {
      return Icons.air_rounded;
    }
    if (lower.contains('toilet') ||
        lower.contains('wc') ||
        lower.contains('bath')) {
      return Icons.bathroom_outlined;
    }
    if (lower.contains('prayer') ||
        lower.contains('surau') ||
        lower.contains('mosque')) {
      return Icons.mosque_outlined;
    }
    if (lower.contains('sound') ||
        lower.contains('speaker') ||
        lower.contains('music')) {
      return Icons.speaker_rounded;
    }
    if (lower.contains('food') || lower.contains('cater')) {
      return Icons.restaurant_menu_rounded;
    }
    if (lower.contains('stage')) {
      return Icons.stadium_rounded;
    }
    if (lower.contains('light') || lower.contains('lighting')) {
      return Icons.lightbulb_outline_rounded;
    }
    if (lower.contains('security') || lower.contains('guard')) {
      return Icons.verified_user_rounded;
    }
    return Icons.check_circle_outline_rounded;
  }

  Widget _buildAmenityChip(String label, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _amenityIconFor(label),
            size: 16,
            color: AppColors.primary,
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCard({
    required IconData icon,
    required String title,
    required String value,
    required ColorScheme colorScheme,
  }) {
    final isCapacity = title == 'Capacity';
    return Container(
      padding: EdgeInsets.all(isCapacity ? 10 : 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: isCapacity ? 32 : 38,
            height: isCapacity ? 32 : 38,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(icon,
                color: AppColors.primary, size: isCapacity ? 18 : 20),
          ),
          SizedBox(height: isCapacity ? 8 : 10),
          Text(
            title,
            style: TextStyle(
              color: colorScheme.onSurfaceVariant,
              fontSize: isCapacity ? 11 : 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: isCapacity ? 14 : 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCapacityPill(ColorScheme colorScheme) {
    if (_hallCapacity == null || _hallCapacity! <= 0) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.groups_rounded, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(
            'Capacity ${_hallCapacity!} guests',
            style: TextStyle(
              color: colorScheme.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title, ColorScheme colorScheme) {
    return Text(
      title,
      style: TextStyle(
        color: colorScheme.onSurface,
        fontSize: 18,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    );
  }

  Widget _buildHighlightCard(String text, ColorScheme colorScheme) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(top: 7),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 15,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildImageHeader(context),
            _buildDetailsSection(context),
          ],
        ),
      ),
      bottomNavigationBar: _buildBookingBottomBar(context),
    );
  }

  Widget _buildImageHeader(BuildContext context) {
    final images = _galleryImages;

    return Stack(
      children: [
        SizedBox(
          height: MediaQuery.of(context).size.height / 2,
          width: MediaQuery.of(context).size.width,
          child: images.isEmpty
              ? Container(
                  color: Colors.grey[300],
                  child: const Center(
                    child:
                        Icon(Icons.broken_image, size: 60, color: Colors.grey),
                  ),
                )
              : PageView.builder(
                  controller: _imagePageController,
                  physics: const PageScrollPhysics(),
                  itemCount: images.length,
                  onPageChanged: (index) {
                    if (mounted) {
                      setState(() {
                        _currentImageIndex = index;
                      });
                    }
                  },
                  itemBuilder: (context, index) {
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _openFullscreenGallery(index),
                      child: Image.network(
                        images[index],
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.grey[300],
                            child: const Center(
                              child: Icon(Icons.broken_image,
                                  size: 60, color: Colors.grey),
                            ),
                          );
                        },
                        loadingBuilder: (BuildContext context, Widget child,
                            ImageChunkEvent? loadingProgress) {
                          if (loadingProgress == null) return child;
                          return Container(
                            color: Colors.grey[200],
                            child: Center(
                              child: CircularProgressIndicator(
                                value: loadingProgress.expectedTotalBytes !=
                                        null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                        loadingProgress.expectedTotalBytes!
                                    : null,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
        IgnorePointer(
          child: _buildGradientOverlay(context),
        ),
        if (images.length > 1)
          Positioned(
            bottom: 18,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '${_currentImageIndex + 1}/${images.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        _buildHeaderContent(context),
      ],
    );
  }

  Future<void> _openFullscreenGallery(int initialIndex) async {
    if (_galleryImages.isEmpty) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _FullscreenGalleryPage(
          images: _galleryImages,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  Widget _buildGradientOverlay(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height / 2,
      width: MediaQuery.of(context).size.width,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.black.withValues(alpha: 0.6),
            Colors.transparent,
            Colors.black.withValues(alpha: 0.1)
          ],
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          stops: const [0.0, 0.5, 1.0],
        ),
      ),
    );
  }

  Widget _buildHeaderContent(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height / 2,
      padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10.0, left: 15.0, right: 15.0),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: Colors.white, size: 24),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.28),
                    padding: const EdgeInsets.all(10),
                  ),
                  onPressed: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    } else {
                      Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                              builder: (context) => const BottomNav()));
                    }
                  },
                ),
                const Spacer(),
                if (_galleryImages.isNotEmpty)
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.28),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.zoom_in_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 28.0,
                      fontWeight: FontWeight.bold,
                      shadows: [
                        Shadow(
                            blurRadius: 3,
                            color: Colors.black87,
                            offset: Offset(1, 1))
                      ]),
                ),
                const SizedBox(height: 10.0),
                if (widget.date.isNotEmpty)
                  Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          color: Colors.white70, size: 18.0),
                      const SizedBox(width: 8.0),
                      Expanded(
                        child: Text(
                          _displayDate,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16.0,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 6.0),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        color: Colors.white70, size: 18.0),
                    const SizedBox(width: 8.0),
                    Expanded(
                      child: Text(
                        widget.location,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.0,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6.0),
                Row(
                  children: [
                    const Icon(Icons.payments_outlined,
                        color: Colors.white70, size: 18.0),
                    const SizedBox(width: 8.0),
                    Text(
                      'RM ${widget.price}/day',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16.0,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6.0),
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildDetailsSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final sections = _extractDetailSections(widget.detail);
    final remainingText = _remainingDetailText(widget.detail);
    final highlights = _extractHighlights(widget.detail);

    final metricCards = <Widget>[];
    for (final entry in sections.entries) {
      final icon = switch (entry.key) {
        'Guest Number' => Icons.people_outlined,
        'Toilet Number' => Icons.bathroom_outlined,
        'Prayer Hall Number' => Icons.mosque_outlined,
        _ => Icons.info_outline_rounded,
      };
      metricCards.add(
        _buildMetricCard(
          icon: icon,
          title: entry.key,
          value: entry.value,
          colorScheme: colorScheme,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Card(
        elevation: 0,
        color: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionTitle('Hall Overview', colorScheme),
              const SizedBox(height: 12),
              _buildCapacityPill(colorScheme),
              if (_hallCapacity != null && _hallCapacity! > 0)
                const SizedBox(height: 12),
              if (metricCards.isNotEmpty)
                GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 122,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: metricCards,
                )
              else
                Text(
                  'No structured highlights were added for this hall.',
                  style: TextStyle(
                    color: colorScheme.onSurfaceVariant,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              if (_hallAmenities.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildSectionTitle('What it offers', colorScheme),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: _hallAmenities
                      .map<Widget>(
                          (amenity) => _buildAmenityChip(amenity, colorScheme))
                      .toList(),
                ),
              ],
              if (highlights.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildSectionTitle('Highlights', colorScheme),
                const SizedBox(height: 10),
                ...highlights.map<Widget>((text) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _buildHighlightCard(text, colorScheme),
                    )),
              ],
              if (remainingText.isNotEmpty) ...[
                const SizedBox(height: 18),
                _buildSectionTitle('Description', colorScheme),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Text(
                    remainingText,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 15.5,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingBottomBar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      padding: EdgeInsets.fromLTRB(20.0, 15.0, 20.0, bottomInset + 15.0),
      decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                spreadRadius: 0,
                blurRadius: 10)
          ],
          border: Border(
              top: BorderSide(color: colorScheme.outlineVariant, width: 1.0))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Price per day",
                        style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 14.0)),
                    const SizedBox(height: 4.0),
                    Text(
                      "RM ${_totalAmount.toString()}",
                      style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 26.0,
                          fontWeight: FontWeight.bold),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              ElevatedButton(
                onPressed: (_checkingBooking || (_userId != null && _userId == _hostId))
                    ? null
                    : () async {
                        if (_userId == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Please log in to request booking.'),
                                backgroundColor: Colors.redAccent),
                          );
                          return;
                        }

                        if (_hasActiveBooking) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const MyRequests(),
                            ),
                          );
                          return;
                        }

                        try {
                          String hallId = widget.hallDocId;
                          DocumentSnapshot hallDoc = await FirebaseFirestore.instance
                              .collection('HallList')
                              .doc(hallId)
                              .get();
                          if (!context.mounted) return;

                          if (!hallDoc.exists) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Hall not found')),
                            );
                            return;
                          }

                          Map<String, dynamic> hallData =
                              hallDoc.data() as Map<String, dynamic>;
                          List<String> bookedDates =
                              List<String>.from(hallData['bookedDates'] ?? []);
                          List<String> unavailableDates =
                              List<String>.from(hallData['unavailableDates'] ?? []);
                          String hostId = hallData['ownerId'] ?? '';

                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => RequestBookingPage(
                                hallId: hallId,
                                hallName: widget.name,
                                hallImage: widget.image,
                                hallDocId: widget.hallDocId,
                                hostId: hostId,
                                location: widget.location,
                                price: widget.price,
                                bookedDates: bookedDates,
                                unavailableDates: unavailableDates,
                              ),
                            ),
                          ).then((_) {
                            _checkActiveBooking(); // Refresh when returning
                          });
                        } catch (e) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e')),
                          );
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: (_userId != null && _userId == _hostId)
                      ? Colors.grey.shade400
                      : (_hasActiveBooking ? Colors.orange : AppColors.primary),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 15,
                  ),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: _checkingBooking
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        (_userId != null && _userId == _hostId)
                            ? "Your Listing"
                            : (_hasActiveBooking ? "Review Booking" : "Request Booking"),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18.0,
                            fontWeight: FontWeight.bold),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: (_loadingHost || _hostId == null || _hostId!.isEmpty || (_userId != null && _userId == _hostId))
                ? null
                : _openMessageHost,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 20),
            label: const Text(
              'Message host',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary, width: 1.2),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FullscreenGalleryPage extends StatefulWidget {
  const _FullscreenGalleryPage({
    required this.images,
    required this.initialIndex,
  });

  final List<String> images;
  final int initialIndex;

  @override
  State<_FullscreenGalleryPage> createState() => _FullscreenGalleryPageState();
}

class _FullscreenGalleryPageState extends State<_FullscreenGalleryPage> {
  late final PageController _controller;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _controller = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.images.length,
            onPageChanged: (value) {
              if (mounted) setState(() => _currentIndex = value);
            },
            itemBuilder: (context, index) {
              return InteractiveViewer(
                minScale: 1,
                maxScale: 3,
                child: Center(
                  child: Image.network(
                    widget.images[index],
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => const Icon(
                      Icons.broken_image,
                      color: Colors.white54,
                      size: 64,
                    ),
                  ),
                ),
              );
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 10, top: 10),
                child: IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black.withValues(alpha: 0.35),
                  ),
                ),
              ),
            ),
          ),
          if (widget.images.length > 1)
            SafeArea(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 22),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_currentIndex + 1}/${widget.images.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
