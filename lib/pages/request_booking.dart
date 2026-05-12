import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/services/encryption_service.dart';
import 'package:eventbookingapp/services/host_message_service.dart';

class RequestBookingPage extends StatefulWidget {
  final String hallId;
  final String hallName;
  final String hallImage;
  final String hallDocId;
  final String hostId;
  final String location;
  final String price;
  final List<String> bookedDates;
  final List<String> unavailableDates;

  const RequestBookingPage({
    super.key,
    required this.hallId,
    required this.hallName,
    required this.hallImage,
    required this.hallDocId,
    required this.hostId,
    required this.location,
    required this.price,
    required this.bookedDates,
    required this.unavailableDates,
  });

  @override
  State<RequestBookingPage> createState() => _RequestBookingPageState();
}

class _RequestBookingPageState extends State<RequestBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final BookingRequestService _bookingService = BookingRequestService();
  final TextEditingController _specialRequestsController =
      TextEditingController();
  final TextEditingController _commentController = TextEditingController();

  String? _userId;
  String? _userName;
  String? _userEmail;
  String? _userPhone;
  DateTimeRange? _selectedRange;
  List<String> _galleryImages = [];
  int _currentImageIndex = 0;
  Set<String> _bookedDateStrings = {};
  Set<String> _unavailableDateStrings = {};
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _hallSubscription;
  String _selectedEventType = 'Wedding';
  final List<String> _eventTypes = [
    'Wedding',
    'Conference',
    'Music',
    'Party',
  ];
  final int _numberOfGuests = 10;
  bool _isSubmitting = false;

  String _normalizeDateKey(String value) {
    try {
      final parsed = DateTime.parse(value);
      final day = DateTime(parsed.year, parsed.month, parsed.day);
      return DateFormat('yyyy-MM-dd').format(day);
    } catch (_) {
      return value.trim();
    }
  }

  Set<String> _normalizeDateSet(Iterable<String> values) {
    return values
        .map(_normalizeDateKey)
        .where((value) => value.isNotEmpty)
        .toSet();
  }

  @override
  void initState() {
    super.initState();
    _bookedDateStrings = _normalizeDateSet(widget.bookedDates);
    _unavailableDateStrings = _normalizeDateSet(widget.unavailableDates);
    _galleryImages = widget.hallImage.isNotEmpty ? [widget.hallImage] : [];
    _loadUserData();
    _listenToHallUpdates();
  }

  @override
  void dispose() {
    _hallSubscription?.cancel();
    _specialRequestsController.dispose();
    _commentController.dispose();
    super.dispose();
  }

  List<String> _extractGalleryImages(Map<String, dynamic> hallData) {
    final raw = hallData['images'];
    if (raw is List) {
      final urls =
          raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      if (urls.isNotEmpty) return urls;
    }

    final fallback = hallData['image']?.toString() ?? '';
    if (fallback.isNotEmpty) return [fallback];
    return _galleryImages;
  }

  void _listenToHallUpdates() {
    _hallSubscription?.cancel();
    _hallSubscription = FirebaseFirestore.instance
        .collection('HallList')
        .doc(widget.hallDocId)
        .snapshots()
        .listen((hallDoc) {
      if (!hallDoc.exists || !mounted) return;

      final hallData = hallDoc.data() ?? <String, dynamic>{};
      final gallery = _extractGalleryImages(hallData);
      final bookedDates = _normalizeDateSet(
        List<String>.from(hallData['bookedDates'] ?? const []),
      );
      final unavailableDates = _normalizeDateSet(
        List<String>.from(hallData['unavailableDates'] ?? const []),
      );

      setState(() {
        _galleryImages = gallery.isNotEmpty ? gallery : _galleryImages;
        _bookedDateStrings = bookedDates.toSet();
        _unavailableDateStrings = unavailableDates.toSet();
      });
    }, onError: (e) {
      debugPrint('Error listening for hall updates: $e');
    });
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await UserDisplay.preferredUsernameForCurrentUser() ??
        await SharedpreferenceHelper().getUserName();
    _userEmail = await SharedpreferenceHelper().getUserEmail();
    _userPhone = await SharedpreferenceHelper().getPhoneNumber();

    // Fetch from Firestore if missing
    if (_userId != null &&
        (_userEmail == null ||
            _userEmail!.isEmpty ||
            _userPhone == null ||
            _userPhone!.isEmpty)) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(_userId)
            .get();
        if (userDoc.exists) {
          final data = userDoc.data() as Map<String, dynamic>;
          if (_userEmail == null || _userEmail!.isEmpty) {
            String rawEmail = data['Email'] ?? data['email'] ?? '';
            if (rawEmail.isNotEmpty) {
              // Try to decrypt if it looks encrypted (contains ':' or is long base64-like string)
              if (rawEmail.contains(':') || rawEmail.length > 50) {
                final decrypted = EncryptionService().decrypt(rawEmail);
                // Only use the decrypted value — never fall back to encrypted raw text
                if (decrypted.isNotEmpty) {
                  _userEmail = decrypted;
                }
              } else {
                _userEmail = rawEmail;
              }
            }
          }
          if (_userPhone == null || _userPhone!.isEmpty) {
            String rawPhone =
                data['Phone'] ?? data['phone'] ?? data['phoneNumber'] ?? '';
            if (rawPhone.isNotEmpty) {
              // Try to decrypt if it looks encrypted (contains ':' or is long base64-like string)
              if (rawPhone.contains(':') || rawPhone.length > 50) {
                final decrypted = EncryptionService().decrypt(rawPhone);
                // Only use the decrypted value — never fall back to encrypted raw text
                if (decrypted.isNotEmpty) {
                  _userPhone = decrypted;
                }
              } else {
                _userPhone = rawPhone;
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Error fetching user data from Firestore: $e');
      }
    }

    // Fallback if still empty to prevent validation error
    if (_userPhone == null || _userPhone!.isEmpty) {
      _userPhone = '0000000000';
    }
    if (_userEmail == null || _userEmail!.isEmpty) {
      _userEmail = 'user@example.com';
    }

    if (mounted) setState(() {});
  }

  bool _isDateBlocked(DateTime day) {
    final normalized = DateTime(day.year, day.month, day.day);
    final dateStr = DateFormat('yyyy-MM-dd').format(normalized);
    return _bookedDateStrings.contains(dateStr) ||
        _unavailableDateStrings.contains(dateStr);
  }

  bool _rangeContainsBlockedDay(DateTimeRange range) {
    for (var d = DateTime(range.start.year, range.start.month, range.start.day);
        !d.isAfter(DateTime(range.end.year, range.end.month, range.end.day));
        d = d.add(const Duration(days: 1))) {
      if (_isDateBlocked(d)) return true;
    }
    return false;
  }

  int _dayCount(DateTimeRange range) {
    final s = DateTime(range.start.year, range.start.month, range.start.day);
    final e = DateTime(range.end.year, range.end.month, range.end.day);
    return e.difference(s).inDays + 1;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Booking'),
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        iconTheme: IconThemeData(color: colorScheme.onSurface),
        surfaceTintColor: Colors.transparent,
      ),
      body: _userId == null
          ? Center(child: CircularProgressIndicator(color: colorScheme.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHallInfo(),
                    const SizedBox(height: 25),
                    const Text(
                      'Booking Details',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 15),
                    _buildDateRangePicker(),
                    const SizedBox(height: 15),
                    _buildEventTypeDropdown(),
                    const SizedBox(height: 15),
                    _buildSpecialRequestsField(),
                    const SizedBox(height: 15),
                    _buildCommentField(),
                    const SizedBox(height: 25),
                    _buildTotalAmount(),
                    const SizedBox(height: 25),
                    _buildSubmitButton(),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildHallInfo() {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      color: colorScheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            child: SizedBox(
              height: 150,
              width: double.infinity,
              child: _galleryImages.isEmpty
                  ? Container(
                      color: colorScheme.surfaceContainerLow,
                      child: Icon(Icons.broken_image,
                          size: 50, color: colorScheme.onSurfaceVariant),
                    )
                  : Stack(
                      children: [
                        PageView.builder(
                          itemCount: _galleryImages.length,
                          onPageChanged: (index) {
                            if (mounted) {
                              setState(() => _currentImageIndex = index);
                            }
                          },
                          itemBuilder: (context, index) {
                            return Image.network(
                              _galleryImages[index],
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                color: colorScheme.surfaceContainerLow,
                                child: Icon(Icons.broken_image,
                                    size: 50,
                                    color: colorScheme.onSurfaceVariant),
                              ),
                            );
                          },
                        ),
                        if (_galleryImages.length > 1)
                          Positioned(
                            bottom: 10,
                            right: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_currentImageIndex + 1}/${_galleryImages.length}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.hallName,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(Icons.location_on,
                        size: 16, color: colorScheme.primary),
                    const SizedBox(width: 4),
                    Text(widget.location,
                        style: TextStyle(color: colorScheme.onSurfaceVariant)),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'RM ${widget.price}/day',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateRangePicker() {
    return InkWell(
      onTap: _pickDateRange,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(18),
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
        ),
        child: Row(
          children: [
            const Icon(Icons.date_range_rounded, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _selectedRange == null
                    ? 'Select dates (multi-day supported)'
                    : _dayCount(_selectedRange!) == 1
                        ? DateFormat('MMMM dd, yyyy')
                            .format(_selectedRange!.start)
                        : '${DateFormat('MMM d, yyyy').format(_selectedRange!.start)} – ${DateFormat('MMM d, yyyy').format(_selectedRange!.end)} (${_dayCount(_selectedRange!)} days)',
                style: TextStyle(
                  fontSize: 16,
                  color: _selectedRange == null
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDateRange() async {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);

    final String? choice = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: Text(
                  'Select Booking Duration',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.today, color: AppColors.primary),
                title: const Text('Single Day'),
                subtitle: const Text('Book for exactly one day'),
                onTap: () => Navigator.pop(context, 'single'),
              ),
              ListTile(
                leading: const Icon(Icons.date_range, color: AppColors.primary),
                title: const Text('Multiple Days'),
                subtitle: const Text('Book for a range of dates'),
                onTap: () => Navigator.pop(context, 'multiple'),
              ),
            ],
          ),
        ),
      ),
    );

    if (choice == null) return;
    if (!mounted) return;

    DateTimeRange? picked;

    if (choice == 'single') {
      if (!mounted) return;
      final DateTime? selectedDate = await showDatePicker(
        context: context,
        initialDate: _selectedRange?.start ?? today,
        firstDate: today,
        lastDate: today.add(const Duration(days: 365)),
        selectableDayPredicate: (day) => !_isDateBlocked(day),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(primary: AppColors.primary),
            ),
            child: child!,
          );
        },
      );
      if (selectedDate != null) {
        picked = DateTimeRange(start: selectedDate, end: selectedDate);
      }
    } else {
      if (!mounted) return;
      picked = await showDateRangePicker(
        context: context,
        initialDateRange: _selectedRange,
        firstDate: today,
        lastDate: today.add(const Duration(days: 365)),
        builder: (context, child) {
          return Theme(
            data: Theme.of(context).copyWith(
              colorScheme: const ColorScheme.light(primary: AppColors.primary),
            ),
            child: child!,
          );
        },
      );
    }

    if (picked != null) {
      if (_rangeContainsBlockedDay(picked)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  'One or more days in that range are booked or unavailable.'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      setState(() {
        _selectedRange = picked;
      });
    }
  }

  Widget _buildEventTypeDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedEventType,
      decoration: InputDecoration(
        labelText: 'Event Type',
        prefixIcon: const Icon(Icons.event, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      items: _eventTypes
          .map((type) => DropdownMenuItem(value: type, child: Text(type)))
          .toList(),
      onChanged: (value) => setState(() => _selectedEventType = value!),
    );
  }

  Widget _buildSpecialRequestsField() {
    return TextFormField(
      controller: _specialRequestsController,
      decoration: InputDecoration(
        labelText: 'Special Requests (Optional)',
        hintText: 'Any special requirements...',
        prefixIcon: const Icon(Icons.note, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      maxLines: 3,
    );
  }

  Widget _buildCommentField() {
    return TextFormField(
      controller: _commentController,
      decoration: InputDecoration(
        labelText: 'Why do you want to book? (Optional)',
        hintText: 'A brief comment for the host...',
        prefixIcon: const Icon(Icons.comment, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerLowest,
      ),
      maxLines: 2,
    );
  }

  Widget _buildTotalAmount() {
    final double pricePerDay = double.tryParse(widget.price) ?? 0;
    final int days = _selectedRange == null ? 0 : _dayCount(_selectedRange!);
    final double total = pricePerDay * (days == 0 ? 0 : days);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .primaryContainer
            .withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_selectedRange != null && days > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Text(
                'RM ${pricePerDay.toStringAsFixed(2)} × $days day${days == 1 ? '' : 's'}',
                style: TextStyle(
                    fontSize: 14,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Amount:',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              Text(
                days == 0 ? '—' : 'RM${total.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isSubmitting ? null : _submitRequest,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          elevation: 0,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        child: _isSubmitting
            ? const CircularProgressIndicator(color: Colors.white)
            : const Text(
                'Submit Booking Request',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
      ),
    );
  }

  Future<void> _submitRequest() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select booking dates')),
      );
      return;
    }

    final String startStr =
        DateFormat('yyyy-MM-dd').format(_selectedRange!.start);
    final String endStr = DateFormat('yyyy-MM-dd').format(_selectedRange!.end);
    final int days = _dayCount(_selectedRange!);
    final double pricePerDay = double.tryParse(widget.price) ?? 0;
    final double totalForRequest = pricePerDay * days;

    setState(() => _isSubmitting = true);

    try {
      // Get host name from Firestore
      DocumentSnapshot hostDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.hostId)
          .get();
      String hostName =
          (hostDoc.data() as Map<String, dynamic>)['Name'] ?? 'Host';

      BookingRequest request = BookingRequest(
        hallId: widget.hallId,
        hallName: widget.hallName,
        hallImage: widget.hallImage,
        hostId: widget.hostId,
        hostName: hostName,
        userId: _userId!,
        userName: _userName ?? 'User',
        userEmail: _userEmail ?? '',
        userPhone: _userPhone ?? '',
        requestedDate: startStr,
        requestedEndDate: startStr == endStr ? null : endStr,
        numberOfGuests: _numberOfGuests,
        eventType: _selectedEventType,
        specialRequests: _specialRequestsController.text.trim().isNotEmpty
            ? _specialRequestsController.text.trim()
            : null,
        totalAmount: totalForRequest,
        requestedAt: DateTime.now(),
      );

      final hostMsgSvc = HostMessageService();
      final guestImageUrl = await SharedpreferenceHelper().getUserImage() ?? '';
      final hostImageUrl =
          (hostDoc.data() as Map<String, dynamic>)['Image']?.toString() ?? '';
      final requestId = await _bookingService.createRequest(request);

      try {
        await hostMsgSvc.sendBookingRequestMessage(
          requestId: requestId,
          guestId: _userId!,
          guestName: _userName ?? 'User',
          guestImageUrl: guestImageUrl,
          hostId: widget.hostId,
          hostName: hostName,
          hostImageUrl: hostImageUrl,
          hallId: widget.hallId,
          hallName: widget.hallName,
          hallImage: widget.hallImage,
          requestedDate: startStr,
          requestedEndDate: startStr == endStr ? null : endStr,
          totalAmount: totalForRequest,
          comment: _commentController.text.trim(),
        );
      } catch (e) {
        debugPrint('Error sending booking request card: $e');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Booking request submitted!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        final userMessage = e is FirebaseException &&
                e.code == 'permission-denied'
            ? 'These dates are no longer available. They may have been booked by someone else. Please try different dates.'
            : AppErrorMessages.forUser(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(userMessage), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
