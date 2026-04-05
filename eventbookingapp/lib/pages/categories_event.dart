import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/detail_page.dart'; // Make sure DetailPage expects Hall/Venue data
import 'package:eventbookingapp/services/database.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:intl/intl.dart';

class CategoriesEvent extends StatefulWidget {
  final String
      eventcategory; // Renaming to hallCategory would be more consistent
  const CategoriesEvent({super.key, required this.eventcategory});

  @override
  State<CategoriesEvent> createState() => _CategoriesEventState();
}

class _CategoriesEventState extends State<CategoriesEvent> {
  // Initialize with a typed, empty stream for better null safety and StreamBuilder happiness
  Stream<QuerySnapshot<Map<String, dynamic>>> _hallStream = Stream.empty();

  @override
  void initState() {
    super.initState();
    _loadHallsByCategory();
  }

  void _loadHallsByCategory() {
    // No async/await needed here if getHallCategories directly returns a Stream
    // The DatabaseMethods().getHallCategories should ideally handle its own errors
    // and return Stream.error if something goes wrong.
    try {
      // Corrected method name
      _hallStream = DatabaseMethods().getHallCategories(widget.eventcategory);
      // No setState needed here if _hallStream is directly used by StreamBuilder
      // and StreamBuilder rebuilds when its stream property changes.
      // However, if getHallCategories were async and returned Future<Stream>,
      // then you'd need setState after the await. Since we changed it to return Stream directly:
      if (mounted) {
        setState(() {
          // This setState is to ensure the StreamBuilder picks up the new stream instance
          // if _loadHallsByCategory was called again for some reason (e.g. category changes).
          // For initial load in initState, it might seem redundant but is harmless.
        });
      }
    } catch (e) {
      debugPrint("Error loading hall categories in UI: $e");
      if (mounted) {
        setState(() {
          _hallStream = Stream.error(e); // Propagate error to StreamBuilder
        });
      }
    }
  }

  Widget _buildHallItem(DocumentSnapshot ds) {
    // It's good practice to cast ds.data() to Map<String, dynamic>
    final data = ds.data() as Map<String, dynamic>?;

    if (data == null) {
      return const SizedBox.shrink(); // Or some error indication
    }

    // Safely access fields, providing default values if they might be missing
    // These field names must match exactly what's in your "HallList" documents
    final String name = data['Name'] as String? ?? 'Unnamed Hall';
    final String location = data['Location'] as String? ?? 'No Location';
    final String price = data['Price'] as String? ?? 'N/A';
    final String dateString = data['Date'] as String? ??
        ''; // Assuming 'Date' is for availability or an event
    final String detail = data['Detail'] as String? ?? 'No Details';
    final String? imageUrl =
        data['Image'] as String?; // Or 'ImageUrl' if you renamed

    String formattedDate = 'Date N/A';
    bool hasPassed =
        false; // Default to not passed or handle if date is irrelevant for halls

    if (dateString.isNotEmpty) {
      try {
        DateTime parsedDate = DateTime.parse(dateString);
        formattedDate = DateFormat('MMM, dd').format(parsedDate);
        // This 'hasPassed' logic might be specific to events.
        // For halls/venues, you might have different availability logic.
        DateTime currentDate = DateTime.now();
        hasPassed = currentDate.isAfter(parsedDate);
      } catch (e) {
        debugPrint("Error parsing date for hall ${data['Name']}: $e");
        // formattedDate remains 'Date N/A'
      }
    }

    // If 'hasPassed' logic is strictly for filtering out past *events*,
    // and this page now shows general halls/venues, you might not need to filter here.
    // Or, if 'Date' represents a specific featured event date at the hall, the logic might stay.
    if (hasPassed) {
      return const SizedBox.shrink(); // Don't show past items
    }

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => DetailPage(
              // Ensure DetailPage is updated to accept these hall/venue details
              // And that the field names like 'Image' are correct
              date: dateString, // Pass the original string or formattedDate
              detail: detail,
              image: imageUrl ??
                  "images/event.jpg", // Pass actual image URL or a placeholder
              location: location,
              name: name,
              price: price,
              hallDocId: ds.id,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.withValues(alpha: 0.15),
              spreadRadius: 1,
              blurRadius: 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(15),
                    topRight: Radius.circular(15),
                  ),
                  child: (imageUrl != null && imageUrl.isNotEmpty)
                      ? Image.network(
                          imageUrl,
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              Image.asset(
                            "images/event.jpg", // Local placeholder
                            height: 200,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return SizedBox(
                              height: 200,
                              width: double.infinity,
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
                        )
                      : Image.asset(
                          // Fallback if imageUrl is null or empty
                          "images/event.jpg", // Local placeholder
                          height: 200,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                ),
                // Only show date overlay if date is relevant and available
                if (dateString.isNotEmpty)
                  Positioned(
                    top: 10.0,
                    left: 10.0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8.0, vertical: 4.0),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.7),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        formattedDate,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16.0,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 22.0,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8.0),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined,
                          color: Colors.blueAccent, size: 18),
                      const SizedBox(width: 5.0),
                      Expanded(
                        child: Text(
                          location,
                          style: TextStyle(
                            color: Colors.grey[700],
                            fontSize: 16.0,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8.0),
                  Text(
                    "RM $price",
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontSize: 20.0,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAllHallsList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _hallStream, // Use the typed stream
      builder: (context,
          AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>> snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Error: ${snapshot.error}"));
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: Text(
                "No halls found in this category.",
                style: TextStyle(fontSize: 18.0, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final halls = snapshot.data!.docs;
        return ListView.builder(
          padding: const EdgeInsets.only(top: 10, bottom: 20),
          // shrinkWrap: true, // Usually not needed if Expanded is its parent
          // primary: false,   // If inside another scrollable
          itemCount: halls.length,
          itemBuilder: (context, index) {
            DocumentSnapshot ds = halls[index];
            return _buildHallItem(ds);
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
              bottom: false, // Only apply safe area to the top
              child: Padding(
                padding: const EdgeInsets.only(
                    left: 12.0, right: 12.0, top: 15.0, bottom: 10.0),
                child: Row(
                  children: [
                    IconButton(
                      // Use IconButton for better semantics and touch area
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                      onPressed: () {
                        Navigator.pop(context);
                      },
                    ),
                    Expanded(
                      child: Text(
                        widget
                            .eventcategory, // Consider renaming to widget.hallCategory
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize:
                              24.0, // Slightly reduced for balance with back button
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(
                        width: 48), // To balance the IconButton on the left
                  ],
                ),
              ),
            ),
            Expanded(
              child: Container(
                width: MediaQuery.of(context).size.width,
                decoration: const BoxDecoration(
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(30),
                    topRight: Radius.circular(30),
                  ),
                  color: Colors.white,
                ),
                child: _buildAllHallsList(), // Use the refactored list builder
              ),
            )
          ],
        ),
      ),
    );
  }
}
