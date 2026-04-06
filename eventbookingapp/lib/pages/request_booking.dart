import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class RequestBookingPage extends StatefulWidget {
  final String hallId;
  final String hallName;
  final String hallImage;
  final String hostId;
  final String location;
  final String price;
  final List<String> bookedDates;
  final List<String> unavailableDates;

  const RequestBookingPage({
    Key? key,
    required this.hallId,
    required this.hallName,
    required this.hallImage,
    required this.hostId,
    required this.location,
    required this.price,
    required this.bookedDates,
    required this.unavailableDates,
  }) : super(key: key);

  @override
  State<RequestBookingPage> createState() => _RequestBookingPageState();
}

class _RequestBookingPageState extends State<RequestBookingPage> {
  final _formKey = GlobalKey<FormState>();
  final BookingRequestService _bookingService = BookingRequestService();
  final TextEditingController _specialRequestsController =
      TextEditingController();

  String? _userId;
  String? _userName;
  String? _userEmail;
  String? _userPhone;
  DateTimeRange? _selectedRange;
  late final Set<String> _bookedDateStrings;
  late final Set<String> _unavailableDateStrings;
  String _selectedEventType = 'Wedding';
  final List<String> _eventTypes = [
    'Wedding',
    'Birthday',
    'Corporate',
    'Conference',
    'Concert',
    'Other'
  ];
  int _numberOfGuests = 10;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _bookedDateStrings = widget.bookedDates.toSet();
    _unavailableDateStrings = widget.unavailableDates.toSet();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await SharedpreferenceHelper().getUserName();
    _userEmail = await SharedpreferenceHelper().getUserEmail();
    // Phone would be loaded from user profile if available
    _userPhone = ''; // Placeholder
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Booking'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: _userId == null
          ? const Center(child: CircularProgressIndicator())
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
                    _buildGuestsField(),
                    const SizedBox(height: 15),
                    _buildSpecialRequestsField(),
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
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            child: Image.network(
              widget.hallImage,
              height: 150,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 150,
                width: double.infinity,
                color: Colors.grey.shade200,
                child: Icon(Icons.broken_image, size: 50, color: Colors.grey.shade400),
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
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(Icons.location_on,
                        size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(widget.location,
                        style: TextStyle(color: Colors.grey.shade600)),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  'RM ${widget.price}/day',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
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
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
          color: Colors.grey.shade50,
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
                      ? Colors.grey.shade600
                      : Colors.black,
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

    final DateTimeRange? picked = await showDateRangePicker(
      context: context,
      initialDateRange: _selectedRange,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      selectableDayPredicate:
          (DateTime day, DateTime? rangeStart, DateTime? rangeEnd) =>
              !_isDateBlocked(day),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );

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
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      items: _eventTypes
          .map((type) => DropdownMenuItem(value: type, child: Text(type)))
          .toList(),
      onChanged: (value) => setState(() => _selectedEventType = value!),
    );
  }

  Widget _buildGuestsField() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade300),
        borderRadius: BorderRadius.circular(12),
        color: Colors.grey.shade50,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.people, color: AppColors.primary),
              const SizedBox(width: 8),
              const Text(
                'Number of Guests',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                '$_numberOfGuests',
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Slider(
            value: _numberOfGuests.toDouble(),
            min: 10,
            max: 1000,
            divisions: 99,
            label: '$_numberOfGuests guests',
            activeColor: AppColors.primary,
            onChanged: (value) {
              setState(() => _numberOfGuests = value.round());
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSpecialRequestsField() {
    return TextFormField(
      controller: _specialRequestsController,
      decoration: InputDecoration(
        labelText: 'Special Requests (Optional)',
        hintText: 'Any special requirements...',
        prefixIcon: const Icon(Icons.note, color: AppColors.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      maxLines: 3,
    );
  }

  Widget _buildTotalAmount() {
    final double pricePerDay = double.tryParse(widget.price) ?? 0;
    final int days = _selectedRange == null
        ? 0
        : _dayCount(_selectedRange!);
    final double total = pricePerDay * (days == 0 ? 0 : days);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_selectedRange != null && days > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Text(
                'RM ${pricePerDay.toStringAsFixed(2)} × $days day${days == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade700),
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
                days == 0
                    ? '—'
                    : 'RM${total.toStringAsFixed(2)}',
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
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

      await _bookingService.createRequest(request);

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _specialRequestsController.dispose();
    super.dispose();
  }
}
