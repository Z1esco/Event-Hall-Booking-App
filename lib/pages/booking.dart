import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:intl/intl.dart';

class Booking extends StatefulWidget {
  const Booking({super.key});

  @override
  State<Booking> createState() => _BookingState();
}

class _BookingState extends State<Booking> {
  Stream<QuerySnapshot<Map<String, dynamic>>> _bookingStream = Stream.empty();
  Future<void>? _loadDataFuture;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadDataFuture = _initializeBookingsStream();
  }

  Future<void> _initializeBookingsStream() async {
    try {
      final String? userId = await SharedpreferenceHelper().getUserId();
      _currentUserId = userId;
      if (mounted) {
        if (userId != null && userId.isNotEmpty) {
          setState(() {
            _bookingStream = DatabaseMethods().getUserBookings(userId);
          });
        } else {
          // Keep this debugPrint for diagnosing login issues if they occur
          debugPrint(
              "User ID is null or empty in _initializeBookingsStream. Cannot load bookings.");
          setState(() {
            _bookingStream = Stream.empty();
          });
        }
      }
    } catch (e) {
      debugPrint("Error initializing bookings stream: $e");
      if (mounted) {
        setState(() {
          _bookingStream = Stream.error(e);
        });
      }
    }
  }

  Future<void> _deleteBooking(String bookingId) async {
    if (_currentUserId == null || _currentUserId!.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: User not identified.')),
        );
      }
      return;
    }

    bool? confirmDelete = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Confirm Delete'),
          content: const Text(
              'Are you sure you want to delete this booking? This action cannot be undone.'),
          actions: <Widget>[
            TextButton(
              child: const Text('Cancel'),
              onPressed: () {
                Navigator.of(context).pop(false);
              },
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: Colors.red),
              child: const Text('Delete'),
              onPressed: () {
                Navigator.of(context).pop(true);
              },
            ),
          ],
        );
      },
    );

    if (confirmDelete == true) {
      try {
        await DatabaseMethods().deleteUserBooking(_currentUserId!, bookingId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Booking deleted successfully!'),
                backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('Failed to delete booking: ${e.toString()}'),
                backgroundColor: Colors.redAccent),
          );
        }
        debugPrint("Error deleting booking from UI: $e");
      }
    }
  }

  Widget _buildBookingCard(DocumentSnapshot ds) {
    final data = ds.data() as Map<String, dynamic>?;
    final String bookingId = ds.id;

    if (data == null) {
      return const Card(child: ListTile(title: Text("Invalid booking data")));
    }

    final String location = data['Location'] as String? ?? 'No Location';
    final String hallName = data['HallName'] as String? ?? 'Unnamed Hall';

    String displayDate = 'Date not specified';
    dynamic dateData = data['DateOfEventOrBooking'];

    // Minimal logging for persistent issues - remove if not needed after fixing
    // print("Booking ID: $bookingId, Raw dateData: $dateData, Type: ${dateData?.runtimeType}");

    if (dateData is Timestamp) {
      DateTime eventDateTime = dateData.toDate();
      try {
        displayDate = DateFormat('MMM dd, yyyy').format(eventDateTime);
      } catch (e) {
        debugPrint("Error formatting Timestamp for $bookingId: $e");
        displayDate = eventDateTime.toIso8601String().substring(0, 10);
      }
    } else if (dateData is String) {
      if (dateData.isNotEmpty) {
        try {
          // !!! THIS IS THE MOST LIKELY PLACE TO ADJUST FOR OLD STRING DATES !!!
          // If your old string dates are NOT "YYYY-MM-DD" or ISO8601,
          // you MUST change `DateTime.parse(dateData)` to:
          // DateTime parsedDate = DateFormat('your_actual_old_string_format').parse(dateData);
          // For example, if it's "dd/MM/yyyy":
          // DateTime parsedDate = DateFormat('dd/MM/yyyy').parse(dateData);
          DateTime parsedDate = DateTime.parse(dateData);
          displayDate = DateFormat('MMM dd, yyyy').format(parsedDate);
        } catch (e) {
          // If parsing fails, it will print and 'displayDate' might remain the raw problematic string
          debugPrint(
              "Error parsing date String '$dateData' for $bookingId: $e. Using raw string or fallback.");
          displayDate =
              dateData; // Shows the original string that failed to parse
        }
      } else {
        // This case handles dateData == ""
        displayDate = 'Date not specified';
      }
    } else if (dateData == null) {
      // This case handles dateData == null
      displayDate = 'Date not specified';
    } else {
      // Handles any other unexpected type
      debugPrint(
          "Unexpected type for DateOfEventOrBooking for $bookingId: ${dateData.runtimeType}");
      displayDate = 'Invalid date data';
    }

    final String bookedUnits = data['BookedUnits'] as String? ?? 'N/A';
    final String totalAmount = data['TotalAmount'] as String? ?? '0.00';
    final String? imageUrl = data['HallImage'] as String?;
    final String pricePerUnit = data['PricePerUnit'] as String? ?? 'N/A';
    final String hallDetails =
        data['HallDetails'] as String? ?? 'No details available.';

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 8.0),
      padding: const EdgeInsets.all(12.0),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade300, width: 1.0),
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withValues(alpha: 0.1),
            spreadRadius: 1,
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.location_on_outlined,
                  color: Colors.blueAccent, size: 22),
              const SizedBox(width: 8.0),
              Expanded(
                child: Text(
                  location,
                  style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 18.0,
                      fontWeight: FontWeight.w500),
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.delete_forever, color: Colors.redAccent),
                tooltip: 'Delete Booking',
                onPressed: () {
                  _deleteBooking(bookingId);
                },
              ),
            ],
          ),
          const Divider(height: 10, thickness: 1),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: imageUrl != null && imageUrl.isNotEmpty
                    ? Image.network(
                        imageUrl,
                        height: 100,
                        width: 100,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            Image.asset("images/event.jpg",
                                height: 100, width: 100, fit: BoxFit.cover),
                        loadingBuilder: (context, child, loadingProgress) {
                          if (loadingProgress == null) return child;
                          return SizedBox(
                            height: 100,
                            width: 100,
                            child: Center(
                                child: CircularProgressIndicator(
                              value: loadingProgress.expectedTotalBytes != null
                                  ? loadingProgress.cumulativeBytesLoaded /
                                      loadingProgress.expectedTotalBytes!
                                  : null,
                            )),
                          );
                        },
                      )
                    : Image.asset(
                        "images/event.jpg",
                        height: 100,
                        width: 100,
                        fit: BoxFit.cover,
                      ),
              ),
              const SizedBox(width: 15.0),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hallName,
                      style: const TextStyle(
                          color: Colors.black,
                          fontSize: 19.0,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8.0),
                    Row(
                      children: [
                        const Icon(Icons.calendar_month,
                            color: Colors.blueAccent, size: 18),
                        const SizedBox(width: 5.0),
                        Expanded(
                          child: Text(
                            displayDate,
                            style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 16.0,
                                fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6.0),
                    Row(
                      children: [
                        const Icon(Icons.date_range,
                            color: Colors.blueAccent, size: 18),
                        const SizedBox(width: 8.0),
                        Flexible(
                          child: Text(
                            "$bookedUnits Days",
                            style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 16.0,
                                fontWeight: FontWeight.w500),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 10.0),
                        const Icon(Icons.monetization_on,
                            color: Colors.green, size: 18),
                        const SizedBox(width: 5.0),
                        Flexible(
                          child: Text(
                            "RM$totalAmount",
                            style: const TextStyle(
                                color: Colors.green,
                                fontSize: 18.0,
                                fontWeight: FontWeight.bold),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6.0),
                    if (pricePerUnit != 'N/A')
                      Row(
                        children: [
                          const Icon(Icons.attach_money,
                              color: Colors.blueAccent, size: 18),
                          const SizedBox(width: 5.0),
                          Text(
                            "Price: RM$pricePerUnit /unit",
                            style: const TextStyle(
                                color: Colors.black54,
                                fontSize: 15.0,
                                fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    const SizedBox(height: 6.0),
                    if (hallDetails != 'No details available.')
                      Text(
                        hallDetails,
                        style: const TextStyle(
                          color: Colors.black54,
                          fontSize: 14.0,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              )
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAllBookings() {
    return FutureBuilder<void>(
      future: _loadDataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            _currentUserId == null) {
          return const Center(child: CircularProgressIndicator());
        } else if (snapshot.hasError) {
          return Center(
              child: Text("Error loading initial data: ${snapshot.error}"));
        }
        if (_currentUserId == null || _currentUserId!.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                "Please login/signup to view bookings.",
                style: TextStyle(fontSize: 18.0, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _bookingStream,
          builder: (context,
              AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>
                  streamSnapshot) {
            if (streamSnapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (streamSnapshot.hasError) {
              return Center(
                  child:
                      Text("Error fetching bookings: ${streamSnapshot.error}"));
            }
            if (!streamSnapshot.hasData || streamSnapshot.data!.docs.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.event_busy_outlined,
                          size: 60, color: Colors.grey),
                      SizedBox(height: 16),
                      Text(
                        "You have no bookings yet.",
                        style: TextStyle(fontSize: 18.0, color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              );
            }

            final bookings = streamSnapshot.data!.docs;
            return ListView.builder(
              padding: const EdgeInsets.only(top: 8.0, bottom: 16.0),
              itemCount: bookings.length,
              itemBuilder: (context, index) {
                DocumentSnapshot ds = bookings[index];
                return _buildBookingCard(ds);
              },
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              AppColors.gradientTop,
              AppColors.surfaceMuted,
              AppColors.surface,
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          children: [
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.only(top: 20.0, bottom: 10.0),
                child: const Text(
                  "My Bookings",
                  style: TextStyle(
                      color: Colors.black87,
                      fontSize: 28.0,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
            Expanded(
              child: Container(
                width: MediaQuery.of(context).size.width,
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30)),
                  color: Colors.white,
                ),
                child: _buildAllBookings(),
              ),
            )
          ],
        ),
      ),
    );
  }
}
