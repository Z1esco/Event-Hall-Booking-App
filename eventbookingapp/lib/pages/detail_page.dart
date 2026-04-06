import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/host_chat_page.dart';
import 'package:eventbookingapp/pages/request_booking.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/host_message_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';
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
  bool _loadingHost = true;
  List<String> _galleryImages = [];
  int _currentImageIndex = 0;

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

  List<String> _extractGalleryImages(Map<String, dynamic> hallData) {
    final raw = hallData['images'] ?? hallData['Images'];
    if (raw is List) {
      final urls = raw
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (urls.isNotEmpty) return urls;
    }

    final fallback = (hallData['Image'] ?? hallData['image'])?.toString() ?? '';
    if (fallback.isNotEmpty) return [fallback];
    return _galleryImages;
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    if (mounted) {
      setState(() {});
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
      }
      if (mounted) {
        setState(() {
          _galleryImages = gallery;
          _hostName = name;
          _loadingHost = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingHost = false);
    }
  }

  Future<void> _openMessageHost() async {
    if (_userId == null || _userId!.isEmpty) {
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
    if (_userId == _hostId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This is your own listing.')),
      );
      return;
    }
    final guestName = await SharedpreferenceHelper().getUserName() ?? 'Guest';
    try {
      final svc = HostMessageService();
      final id = await svc.ensureConversation(
        guestId: _userId!,
        guestName: guestName,
        hostId: _hostId!,
        hallId: widget.hallDocId,
        hallName: widget.name,
        hostName: _hostName ?? 'Host',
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
    final match = RegExp(pattern, caseSensitive: false, multiLine: true)
        .firstMatch(text);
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
    final keywords = ['guest', 'toilet', 'prayer', 'wc', 'restroom', 'restrooms'];
    final lines = detail.split(RegExp(r'\r?\n'));
    final remaining = lines.where((line) {
      final lower = line.toLowerCase();
      return keywords.every((k) => !lower.contains(k));
    });
    return remaining.join('\n').trim();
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
                    child: Icon(Icons.broken_image, size: 60, color: Colors.grey),
                  ),
                )
              : PageView.builder(
                  itemCount: images.length,
                  onPageChanged: (index) {
                    if (mounted) {
                      setState(() {
                        _currentImageIndex = index;
                      });
                    }
                  },
                  itemBuilder: (context, index) {
                    return Image.network(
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
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
        _buildGradientOverlay(context),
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
            padding: const EdgeInsets.only(top: 10.0, left: 15.0),
            child: IconButton(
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
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildDetailsSection(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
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
              Text(
                "About ${widget.name}",
                style: TextStyle(
                    color: colorScheme.onSurface,
                    fontSize: 22.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12.0),
              Builder(
                builder: (context) {
                  final sections = _extractDetailSections(widget.detail);
                  if (sections.isEmpty) {
                    return Text(
                      widget.detail,
                      style: TextStyle(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 16.0,
                        height: 1.5,
                      ),
                    );
                  }

                  final remainingText = _remainingDetailText(widget.detail);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ...sections.entries.map((e) {
                        switch (e.key) {
                          case 'Guest Number':
                            return _buildInfoSection(
                              icon: Icons.people_outlined,
                              title: e.key,
                              value: e.value,
                            );
                          case 'Toilet Number':
                            return _buildInfoSection(
                              icon: Icons.bathroom_outlined,
                              title: e.key,
                              value: e.value,
                            );
                          case 'Prayer Hall Number':
                            return _buildInfoSection(
                              icon: Icons.mosque_outlined,
                              title: e.key,
                              value: e.value,
                            );
                          default:
                            return _buildInfoSection(
                              icon: Icons.info_outline_rounded,
                              title: e.key,
                              value: e.value,
                            );
                        }
                      }),
                      if (remainingText.isNotEmpty) ...[
                        const SizedBox(height: 14.0),
                        Text(
                          remainingText,
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 15.5,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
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
          border:
              Border(top: BorderSide(color: colorScheme.outlineVariant, width: 1.0))),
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
                        color: colorScheme.onSurfaceVariant, fontSize: 14.0)),
                  const SizedBox(height: 4.0),
                  Text(
                    "RM ${_totalAmount.toString()}/day",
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
                onPressed: () async {
                  if (_userId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Please log in to request booking.'),
                          backgroundColor: Colors.redAccent),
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
                    );
                  } catch (e) {
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error: $e')),
                    );
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 15,
                  ),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                ),
                child: const Text(
                  "Request Booking",
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18.0,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: (_loadingHost || _hostId == null || _hostId!.isEmpty)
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
