import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:eventbookingapp/services/shared_pref.dart';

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
  final TextEditingController _guestsController = TextEditingController();
  final TextEditingController _specialRequestsController = TextEditingController();

  String? _userId;
  String? _userName;
  String? _userEmail;
  String? _userPhone;
  DateTime? _selectedDate;
  String _selectedEventType = 'Wedding';
  final List<String> _eventTypes = [
    'Wedding',
    'Birthday',
    'Corporate',
    'Conference',
    'Concert',
    'Other'
  ];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userId = await SharedpreferenceHelper().getUserId();
    _userName = await SharedpreferenceHelper().getUserName();
    _userEmail = await SharedpreferenceHelper().getUserEmail();
    // Phone would be loaded from user profile if available
    _userPhone = ''; // Placeholder
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request Booking'),
        backgroundColor: const Color(0xff6351ec),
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
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 15),
                    _buildDatePicker(),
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
                    Icon(Icons.location_on, size: 16, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text(widget.location,
                        style: TextStyle(color: Colors.grey.shade600)),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '\$${widget.price}/day',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xff6351ec),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDatePicker() {
    return InkWell(
      onTap: _pickDate,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(12),
          color: Colors.grey.shade50,
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today, color: Color(0xff6351ec)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _selectedDate == null
                    ? 'Select Date'
                    : DateFormat('MMMM dd, yyyy').format(_selectedDate!),
                style: TextStyle(
                  fontSize: 16,
                  color: _selectedDate == null ? Colors.grey.shade600 : Colors.black,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(primary: Color(0xff6351ec)),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      String dateStr = DateFormat('yyyy-MM-dd').format(picked);
      
      // Check if date is already booked
      if (widget.bookedDates.contains(dateStr)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This date is already booked'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }

      // Check if date is unavailable
      if (widget.unavailableDates.contains(dateStr)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('This date is not available'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        return;
      }

      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Widget _buildEventTypeDropdown() {
    return DropdownButtonFormField<String>(
      value: _selectedEventType,
      decoration: InputDecoration(
        labelText: 'Event Type',
        prefixIcon: const Icon(Icons.event, color: Color(0xff6351ec)),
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
    return TextFormField(
      controller: _guestsController,
      decoration: InputDecoration(
        labelText: 'Number of Guests',
        hintText: 'e.g., 100',
        prefixIcon: const Icon(Icons.people, color: Color(0xff6351ec)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      keyboardType: TextInputType.number,
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Required';
        }
        if (int.tryParse(value) == null) {
          return 'Enter a valid number';
        }
        return null;
      },
    );
  }

  Widget _buildSpecialRequestsField() {
    return TextFormField(
      controller: _specialRequestsController,
      decoration: InputDecoration(
        labelText: 'Special Requests (Optional)',
        hintText: 'Any special requirements...',
        prefixIcon: const Icon(Icons.note, color: Color(0xff6351ec)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        filled: true,
        fillColor: Colors.grey.shade50,
      ),
      maxLines: 3,
    );
  }

  Widget _buildTotalAmount() {
    double price = double.tryParse(widget.price) ?? 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xff6351ec).withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Total Amount:',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          Text(
            '\$${price.toStringAsFixed(2)}',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xff6351ec),
            ),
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
          backgroundColor: const Color(0xff6351ec),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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

    if (_selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a date')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Get host name from Firestore
      DocumentSnapshot hostDoc =
          await FirebaseFirestore.instance.collection('users').doc(widget.hostId).get();
      String hostName = (hostDoc.data() as Map<String, dynamic>)['Name'] ?? 'Host';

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
        requestedDate: DateFormat('yyyy-MM-dd').format(_selectedDate!),
        numberOfGuests: int.parse(_guestsController.text),
        eventType: _selectedEventType,
        specialRequests: _specialRequestsController.text.trim().isNotEmpty
            ? _specialRequestsController.text.trim()
            : null,
        totalAmount: double.tryParse(widget.price) ?? 0,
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
    _guestsController.dispose();
    _specialRequestsController.dispose();
    super.dispose();
  }
}
