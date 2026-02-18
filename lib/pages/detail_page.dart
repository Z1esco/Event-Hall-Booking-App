import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/pages/request_booking.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:eventbookingapp/pages/bottomnav.dart';

class DetailPage extends StatefulWidget {
  final String image;
  final String name;
  final String location;
  final String date; // This is expected to be a String, e.g., "YYYY-MM-DD"
  final String detail;
  final String price;

  const DetailPage({
    Key? key,
    required this.date,
    required this.detail,
    required this.image,
    required this.location,
    required this.name,
    required this.price,
  }) : super(key: key);

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  int _bookingUnits = 1;
  int _totalAmount = 0;
  String? _userName;
  String? _userImage;
  String? _userId;
  bool _isProcessingBooking = false;

  @override
  void initState() {
    super.initState();
    try {
      _totalAmount = int.tryParse(widget.price) ?? 0;
    } catch (e) {
      _totalAmount = 0;
    }
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    _userName = await SharedpreferenceHelper().getUserName();
    _userImage = await SharedpreferenceHelper().getUserImage();
    _userId = await SharedpreferenceHelper().getUserId();
    if (mounted) {
      setState(() {});
    }
  }

  void _updateBookingUnits(bool increment) {
    if (mounted) {
      setState(() {
        final int pricePerUnit = int.tryParse(widget.price) ?? 0;
        if (increment) {
          _totalAmount = _totalAmount + pricePerUnit;
          _bookingUnits = _bookingUnits + 1;
        } else {
          if (_bookingUnits > 1) {
            _totalAmount = _totalAmount - pricePerUnit;
            _bookingUnits = _bookingUnits - 1;
          }
        }
      });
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
    return Stack(
      children: [
        Hero(
          tag: widget.image,
          child: Image.network(
            widget.image,
            height: MediaQuery.of(context).size.height / 2,
            width: MediaQuery.of(context).size.width,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              // FIX: Replaced Image.asset with a safe Container/Icon to prevent crash
              return Container(
                height: MediaQuery.of(context).size.height / 2,
                width: MediaQuery.of(context).size.width,
                color: Colors.grey[300],
                child: const Center(
                  child: Icon(Icons.broken_image, size: 60, color: Colors.grey),
                ),
              );
            },
            loadingBuilder: (BuildContext context, Widget child,
                ImageChunkEvent? loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                height: MediaQuery.of(context).size.height / 2,
                width: MediaQuery.of(context).size.width,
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
          ),
        ),
        _buildGradientOverlay(context),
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
            Colors.black.withOpacity(0.6),
            Colors.transparent,
            Colors.black.withOpacity(0.1)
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
                backgroundColor: Colors.black.withOpacity(0.3),
                padding: const EdgeInsets.all(10),
              ),
              onPressed: () {
                if (Navigator.canPop(context)) {
                  Navigator.pop(context);
                } else {
                  Navigator.pushReplacement(context,
                      MaterialPageRoute(builder: (context) => const BottomNav()));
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
              ],
            ),
          )
        ],
      ),
    );
  }

  Widget _buildDetailsSection(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "About ${widget.name}",
            style: TextStyle(
                color: Colors.grey[800],
                fontSize: 22.0,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12.0),
          Text(
            widget.detail,
            style:
            TextStyle(color: Colors.grey[700], fontSize: 16.0, height: 1.5),
          ),
          const SizedBox(height: 30.0),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                "Number of Days:",
                style: TextStyle(
                    color: Colors.grey[800],
                    fontSize: 18.0,
                    fontWeight: FontWeight.bold),
              ),
              Container(
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300, width: 1.5),
                    borderRadius: BorderRadius.circular(10)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(Icons.remove, color: Colors.grey[700]),
                      onPressed: () => _updateBookingUnits(false),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      constraints: const BoxConstraints(),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: Text(
                        _bookingUnits.toString(),
                        style: const TextStyle(
                            color: Color(0xff6351ec),
                            fontSize: 20.0,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.add, color: Colors.grey[700]),
                      onPressed: () => _updateBookingUnits(true),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              )
            ],
          ),
          const SizedBox(height: 20.0),
        ],
      ),
    );
  }

  Widget _buildBookingBottomBar(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          20.0, 15.0, 20.0, MediaQuery.of(context).padding.bottom + 15.0),
      decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.grey.withOpacity(0.2),
                spreadRadius: 0,
                blurRadius: 10)
          ],
          border:
          Border(top: BorderSide(color: Colors.grey.shade200, width: 1.0))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("Total Amount",
                  style:
                  TextStyle(color: Colors.grey.shade600, fontSize: 14.0)),
              const SizedBox(height: 4.0),
              Text(
                "RM ${_totalAmount.toString()}",
                style: const TextStyle(
                    color: Color(0xff6351ec),
                    fontSize: 26.0,
                    fontWeight: FontWeight.bold),
              ),
            ],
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
              
              // Get hall data and navigate to request booking
              try {
                // Get hall ID and data from Firestore
                String hallId = widget.name.replaceAll(' ', '_').toLowerCase();
                DocumentSnapshot hallDoc = await FirebaseFirestore.instance
                    .collection('HallList')
                    .doc(hallId)
                    .get();
                
                if (!hallDoc.exists) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Hall not found')),
                    );
                  }
                  return;
                }
                
                Map<String, dynamic> hallData = hallDoc.data() as Map<String, dynamic>;
                List<String> bookedDates = List<String>.from(hallData['bookedDates'] ?? []);
                List<String> unavailableDates = List<String>.from(hallData['unavailableDates'] ?? []);
                String hostId = hallData['ownerId'] ?? '';
                
                if (mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => RequestBookingPage(
                        hallId: hallId,
                        hallName: widget.name,
                        hallImage: widget.image,
                        hostId: hostId,
                        location: widget.location,
                        price: widget.price,
                        bookedDates: bookedDates,
                        unavailableDates: unavailableDates,
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e')),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xff6351ec),
              padding: const EdgeInsets.symmetric(horizontal: 35, vertical: 15),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              elevation: 2,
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
    );
  }

  Future<void> _handleBookingWithoutPayment() async {
    if (!mounted) return;
    setState(() {
      _isProcessingBooking = true;
    });

    await _saveBookingDetails();

    if (mounted) {
      setState(() {
        _isProcessingBooking = false;
      });
    }
  }

  Future<void> _saveBookingDetails() async {
    if (_userId == null) {
      _showErrorDialog(
          'Booking Error', 'User information missing. Cannot complete booking.');
      return;
    }

    // Parse and validate date
    DateTime? eventDateTime;
    String selectedDate = '';
    if (widget.date.isNotEmpty) {
      try {
        eventDateTime = DateTime.parse(widget.date);
        selectedDate = DateFormat('yyyy-MM-dd').format(eventDateTime);
      } catch (e) {
        debugPrint(
            "DetailPage: Error parsing widget.date ('${widget.date}') into DateTime: $e");
        if (mounted) {
          _showErrorDialog('Invalid Date', 'The selected date format is invalid.');
        }
        return;
      }
    } else {
      if (mounted) {
        _showErrorDialog('Date Required', 'Please select a valid date for booking.');
      }
      return;
    }

    // Get hall ID from widget or generate one
    String hallId = widget.name.replaceAll(' ', '_').toLowerCase();

    // Check availability first
    try {
      bool isAvailable = await DatabaseMethods().checkHallAvailability(
        hallId,
        selectedDate,
      );

      if (!isAvailable) {
        if (!mounted) return;
        _showErrorDialog(
          'Already Booked',
          'Sorry, this hall is already booked for $selectedDate. Please choose another date.',
        );
        return;
      }
    } catch (e) {
      debugPrint("Error checking availability: $e");
    }

    // Prepare booking details
    Map<String, dynamic> bookingDetail = {
      "BookedUnits": _bookingUnits.toString(),
      "TotalAmount": _totalAmount.toString(),
      "HallName": widget.name,
      "HallId": hallId,
      "Location": widget.location,
      "DateOfEventOrBooking":
          eventDateTime != null ? Timestamp.fromDate(eventDateTime) : null,
      "BookerName": _userName ?? "N/A",
      "BookerImage": _userImage,
      "HallImage": widget.image,
      "UserId": _userId,
      "PaymentStatus": "NOT_PAID",
      "PricePerUnit": widget.price,
      "HallDetails": widget.detail,
      "BookingCreationTimestamp": Timestamp.now(),
    };

    try {
      // Use transaction-based booking to prevent double bookings
      Map<String, dynamic> result = await DatabaseMethods()
          .addUserBookingWithTransaction(
        bookingDetail,
        _userId!,
        hallId,
        selectedDate,
      );

      if (!mounted) return;

      if (result['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? 'Booking confirmed!'),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 3),
          ),
        );
        _showSuccessDialog(
          "Booking Confirmed!",
          "Your hall has been reserved for $selectedDate. Payment will be processed separately.",
        );
      } else {
        _showErrorDialog(
          'Booking Failed',
          result['message'] ?? 'Unable to complete booking. Please try again.',
        );
      }
    } catch (dbError) {
      debugPrint("Booking error: $dbError");
      if (mounted) {
        _showErrorDialog(
          'Booking Error',
          'Failed to save booking. Please try again.',
        );
      }
    }
  }

  void _showSuccessDialog(String title, String message) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle_outline,
                color: Colors.green, size: 50),
            const SizedBox(height: 15),
            Text(message, textAlign: TextAlign.center),
          ],
        ),
        actions: [
          TextButton(
            child: const Text("OK",
                style: TextStyle(
                    color: Color(0xff6351ec), fontWeight: FontWeight.bold)),
            onPressed: () {
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String title, String content) {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.bold, color: Colors.redAccent)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.redAccent, size: 50),
            const SizedBox(height: 15),
            Text(content, textAlign: TextAlign.center),
          ],
        ),
        actions: [
          TextButton(
            child: const Text("OK",
                style: TextStyle(
                    color: Color(0xff6351ec), fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}