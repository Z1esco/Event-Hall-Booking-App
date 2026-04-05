import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/database.dart'; // Ensure this path is correct
import 'package:flutter/material.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

// Consider renaming the file to admin_bookings_screen.dart or similar
class AdminBookingsScreen extends StatefulWidget {
  // Renamed from TicketEvent
  const AdminBookingsScreen({super.key});

  @override
  State<AdminBookingsScreen> createState() =>
      _AdminBookingsScreenState(); // Renamed state class
}

class _AdminBookingsScreenState extends State<AdminBookingsScreen> {
  // Renamed state class
  Stream? adminBookingsStream; // Renamed from ticketStream

  @override
  void initState() {
    super.initState();
    _loadAdminBookings(); // Renamed method
  }

  // Renamed from ontheload to _loadAdminBookings
  void _loadAdminBookings() {
    // Call the updated method from DatabaseMethods to get all admin bookings
    adminBookingsStream =
        DatabaseMethods().getAllAdminBookings(); // Returns Stream, not Future
    if (mounted) {
      setState(() {});
    }
  }

  // Renamed from allTickets to _buildBookingsList
  Widget _buildBookingsList() {
    return StreamBuilder(
        stream: adminBookingsStream, // Use the renamed stream
        builder: (context, AsyncSnapshot snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            debugPrint(
              'Error loading admin bookings: ${snapshot.error}',
            );
            return const Center(
                child: Text(
                    'Error loading bookings. Check console.')); // Updated message
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
                child: Text('No bookings found.')); // Updated message
          }

          return ListView.builder(
              padding: EdgeInsets.zero,
              itemCount: snapshot.data!.docs.length,
              itemBuilder: (context, index) {
                DocumentSnapshot ds = snapshot.data!.docs[index];
                var data = ds.data() as Map<String, dynamic>? ?? {};

                // Field names from your booking data structure:
                // Ensure these match what you're saving in 'AdminBookings'
                // For example, if you saved "HallName" instead of "Event" when booking:
                String itemName = data['HallName'] ??
                    data['Event'] ??
                    'N/A'; // Check your data
                String imageUrl = data['EventImage'] ??
                    data['HallImage'] ??
                    ''; // Check your data
                String location = data['Location'] ?? 'N/A';
                String bookingDate =
                    data['Date'] ?? 'N/A'; // Or specific booking/event date
                String userName = data['Name'] ?? 'N/A'; // User who booked
                String quantity = data['Number'] ?? 'N/A';
                String totalAmount = data['Total'] ?? '0';

                return Container(
                  margin: const EdgeInsets.symmetric(
                      horizontal: 20.0, vertical: 10.0),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: Colors.black38, width: 1.5),
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.grey.withValues(alpha: 0.2),
                          spreadRadius: 1,
                          blurRadius: 3,
                          offset: const Offset(0, 2),
                        )
                      ]),
                  child: Column(
                    children: [
                      const SizedBox(height: 15.0),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              color: Colors.blueAccent,
                              size: 22,
                            ),
                            const SizedBox(width: 10.0),
                            Expanded(
                              child: Text(
                                location,
                                style: const TextStyle(
                                    color: Colors.black87,
                                    fontSize: 18.0,
                                    fontWeight: FontWeight.w500),
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 20, thickness: 1),
                      Padding(
                        padding: const EdgeInsets.only(
                            left: 15.0, right: 15.0, bottom: 15.0),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: imageUrl.isNotEmpty
                                  ? Image.network(
                                      imageUrl,
                                      height: 100,
                                      width: 100,
                                      fit: BoxFit.cover,
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                        return Container(
                                          height: 100,
                                          width: 100,
                                          color: Colors.grey[300],
                                          child: Icon(Icons.broken_image,
                                              color: Colors.grey[600]),
                                        );
                                      },
                                      loadingBuilder: (BuildContext context,
                                          Widget child,
                                          ImageChunkEvent? loadingProgress) {
                                        if (loadingProgress == null) {
                                          return child;
                                        }
                                        return SizedBox(
                                          // Changed Container to SizedBox for consistency
                                          height: 100,
                                          width: 100,
                                          child: Center(
                                            child: CircularProgressIndicator(
                                              value: loadingProgress
                                                          .expectedTotalBytes !=
                                                      null
                                                  ? loadingProgress
                                                          .cumulativeBytesLoaded /
                                                      loadingProgress
                                                          .expectedTotalBytes!
                                                  : null,
                                              strokeWidth: 2.0,
                                            ),
                                          ),
                                        );
                                      },
                                    )
                                  : Container(
                                      height: 100,
                                      width: 100,
                                      color: Colors.grey[300],
                                      child: Icon(Icons.image_not_supported,
                                          color: Colors.grey[600]),
                                    ),
                            ),
                            const SizedBox(width: 15.0),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    // Display Hall Name or Event Name
                                    itemName,
                                    style: const TextStyle(
                                        color: Colors.black,
                                        fontSize: 17.0,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 8.0),
                                  _buildDetailRow(
                                      Icons.calendar_month, bookingDate),
                                  const SizedBox(height: 6.0),
                                  _buildDetailRow(
                                      Icons.person, userName), // User's name
                                  const SizedBox(height: 6.0),
                                  Row(
                                    children: [
                                      const Icon(Icons.group,
                                          color: Colors.blueAccent, size: 18),
                                      const SizedBox(width: 5.0),
                                      Text(
                                        "Qty: $quantity",
                                        style: const TextStyle(
                                            color: Colors.black87,
                                            fontSize: 15.0),
                                      ),
                                      const SizedBox(width: 15.0),
                                      const Icon(Icons.monetization_on,
                                          color: Colors.green, size: 18),
                                      const SizedBox(width: 5.0),
                                      Text(
                                        "\$$totalAmount",
                                        style: const TextStyle(
                                            color: Colors.green,
                                            fontSize: 17.0,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  )
                                ],
                              ),
                            )
                          ],
                        ),
                      )
                    ],
                  ),
                );
              });
        });
  }

  Widget _buildDetailRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(
          icon,
          color: Colors.blueAccent,
          size: 18,
        ),
        const SizedBox(width: 8.0),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
                color: Colors.black87,
                fontSize: 15.0,
                fontWeight: FontWeight.w500),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_outlined,
              color: AppColors.primary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          // Updated AppBar title
          "All Bookings", // Or "Admin Bookings", "Manage Bookings"
          style: TextStyle(
              color: AppColors.primary,
              fontSize: 22.0,
              fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 1.0,
        centerTitle: true,
      ),
      body: Column(
        // Removed unnecessary Container
        children: [
          Expanded(
            child: _buildBookingsList(), // Call the renamed widget method
          ),
        ],
      ),
    );
  }
}
