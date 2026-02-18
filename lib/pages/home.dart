// ===========================================================================
// Home screen
// - Shows nearby halls, categories, and search
// - Uses location and Firestore data to personalize content
// ===========================================================================

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:eventbookingapp/pages/categories_event.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  Stream<QuerySnapshot<Map<String, dynamic>>>? _hallStream;
  StreamSubscription? _hallStreamSubscription;
  List<Map<String, dynamic>> _allHallsData = [];

  String? _currentCity;
  String? _displayNameFromSharedPref;

  late Stream<User?> _authStream;
  User? _currentUser;

  bool _searchActive = false;
  List<Map<String, dynamic>> _tempSearchStore = [];
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;

  bool _isLoadingLocation = true;
  bool _isLoadingUserDetails = true;
  bool _isLoadingHalls = true;

  @override
  void initState() {
    super.initState();
    _authStream = FirebaseAuth.instance.authStateChanges();
    _authStream.listen((User? user) {
      _currentUser = user;
      _loadUserDetails();
    });
    _onViewLoad();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _debounce?.cancel();
    _hallStreamSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadUserDetails() async {
    setState(() => _isLoadingUserDetails = true);
    _displayNameFromSharedPref = await SharedpreferenceHelper().getUserName();
    if (mounted) {
      setState(() => _isLoadingUserDetails = false);
    }
  }

  Future<void> _getCurrentCity() async {
    setState(() => _isLoadingLocation = true);
    try {
      LocationPermission permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _currentCity = "Permission Denied");
        return;
      }
      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );
      List<Placemark> placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);
      if (mounted) {
        if (placemarks.isNotEmpty) {
          setState(() => _currentCity = placemarks.first.locality);
        } else {
          setState(() => _currentCity = "City not found");
        }
      }
    } catch (e) {
      if (mounted) setState(() => _currentCity = "Error: City");
    } finally {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _onViewLoad() async {
    await _getCurrentCity();
    _loadHallsData();
  }

  void _loadHallsData() {
    setState(() => _isLoadingHalls = true);
    _hallStream = DatabaseMethods().getallHalls();
    _hallStreamSubscription?.cancel();
    _hallStreamSubscription = _hallStream!.listen((snapshot) {
      if (mounted) {
        debugPrint("--- Firestore Snapshot Received ---");
        _allHallsData = snapshot.docs.map((doc) {
          var data = doc.data();
          data['id'] = doc.id;
          return data;
        }).toList();

        if (_searchActive && _searchController.text.isNotEmpty) {
          _initiateSearch(_searchController.text);
        }
        setState(() => _isLoadingHalls = false);
        debugPrint("--- Finished Processing Snapshot ---");
      }
    }, onError: (error) {
      debugPrint("Error in _hallStream listener: $error");
      if (mounted) {
        setState(() {
          _isLoadingHalls = false;
          _allHallsData = [];
        });
      }
    });
    if (mounted) setState(() {});
  }

  void _onSearchChanged() {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      _initiateSearch(_searchController.text);
    });
  }

  /// True when [_currentCity] is a real locality (not an error placeholder).
  bool get _hasUsableCity {
    final c = _currentCity;
    if (c == null || c.isEmpty) return false;
    if (c == "Permission Denied" ||
        c == "City not found" ||
        c.startsWith("Error:")) {
      return false;
    }
    return true;
  }

  int _hallCountInCurrentCity() {
    if (!_hasUsableCity) return 0;
    return _allHallsData
        .where((hall) => hall["Location"] == _currentCity)
        .length;
  }

  Widget _buildHallLocationSummary() {
    if (_isLoadingLocation || (_isLoadingHalls && _allHallsData.isEmpty)) {
      return Text(
        "Counting halls in your area…",
        style: TextStyle(
          color: Colors.black.withValues(alpha: 0.55),
          fontSize: 14.0,
        ),
      );
    }

    if (!_hasUsableCity) {
      return Text(
        "Turn on location to see how many halls are listed in your area.",
        style: TextStyle(
          color: Colors.black.withValues(alpha: 0.55),
          fontSize: 14.0,
        ),
      );
    }

    final city = _currentCity!;
    final count = _hallCountInCurrentCity();
    final totalInApp = _allHallsData.length;

    return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withValues(alpha: 0.15),
                  spreadRadius: 1,
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.apartment_outlined,
                  color: AppColors.primary,
                  size: 26,
                ),
                const SizedBox(width: 12.0),
                Expanded(
                  child: Text(
                    "$count ${count == 1 ? 'hall' : 'halls'} in $city",
                    style: const TextStyle(
                      color: Colors.black87,
                      fontSize: 16.0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (count == 0 && totalInApp > 0) ...[
            const SizedBox(height: 12.0),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  color: Colors.red.shade600,
                  size: 22,
                ),
                const SizedBox(width: 10.0),
                Expanded(
                  child: Text(
                    "No halls are listed in your city yet, but there are other halls you can explore below.",
                    style: TextStyle(
                      color: AppColors.primary.withValues(alpha: 0.85),
                      fontSize: 14.0,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
    );
  }

  void _initiateSearch(String query) {
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _tempSearchStore = [];
          _searchActive = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _searchActive = true;
        _tempSearchStore = _allHallsData.where((hall) {
          String name = hall['Name']?.toString().toLowerCase() ?? "";
          String location = hall['Location']?.toString().toLowerCase() ?? "";
          String category = hall['Category']?.toString().toLowerCase() ?? "";
          return name.contains(query.toLowerCase()) ||
              location.contains(query.toLowerCase()) ||
              category.contains(query.toLowerCase());
        }).toList();
      });
    }
  }

  Widget _allHallsWidget() {
    if (_isLoadingHalls && _allHallsData.isEmpty) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20.0),
              child: CircularProgressIndicator()));
    }

    if (!_isLoadingHalls && _allHallsData.isEmpty) {
      return Center(
          child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30.0),
        child: Text(
          _currentCity != null &&
                  _currentCity != "Permission Denied" &&
                  _currentCity != "City not found" &&
                  !_currentCity!.startsWith("Error:")
              ? 'No halls found in $_currentCity yet.'
              : 'No halls available at the moment. Check back later!',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16.0),
        ),
      ));
    }

    List<Map<String, dynamic>> displayHalls = _allHallsData;
    bool isFilteredByCity = false;
    if (_currentCity != null &&
        _currentCity != "Permission Denied" &&
        _currentCity != "City not found" &&
        !_currentCity!.startsWith("Error:")) {
      List<Map<String, dynamic>> cityHalls = _allHallsData
          .where((hall) => hall["Location"] == _currentCity)
          .toList();
      if (cityHalls.isNotEmpty) {
        displayHalls = cityHalls.take(5).toList();
        isFilteredByCity = true;
      } else {
        displayHalls = _allHallsData.take(5).toList();
      }
    } else {
      displayHalls = _allHallsData.take(5).toList();
    }

    if (displayHalls.isEmpty && !_isLoadingHalls) {
      return Center(
          child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 30.0),
        child: Text(
            isFilteredByCity
                ? 'No halls match the current criteria in $_currentCity.'
                : 'No halls available to display currently.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16.0)),
      ));
    }

    return ListView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: displayHalls.length,
        itemBuilder: (context, index) {
          Map<String, dynamic> ds = displayHalls[index];
          String imageUrl = ds["Image"] as String? ?? "";

          String displayDateText = "";
          bool canShowDate = false;
          dynamic rawDateValue = ds["ListingDate"];

          if (rawDateValue is String && rawDateValue.isNotEmpty) {
            try {
              DateFormat inputFormat = DateFormat('yyyy-MM-dd');
              DateTime parsedEventDate = inputFormat.parse(rawDateValue);
              DateFormat outputFormat = DateFormat('yyyy-MM-dd');
              displayDateText = outputFormat.format(parsedEventDate);
              canShowDate = true;
            } catch (e) {
              canShowDate = false;
            }
          } else if (rawDateValue is Timestamp) {
            try {
              DateTime parsedEventDate = rawDateValue.toDate();
              DateFormat outputFormat = DateFormat('yyyy-MM-dd');
              displayDateText = outputFormat.format(parsedEventDate);
              canShowDate = true;
            } catch (e) {
              canShowDate = false;
            }
          }

          String dateForDetailPage = "";
          if (rawDateValue is String) {
            dateForDetailPage = rawDateValue;
          } else if (rawDateValue is Timestamp) {
            dateForDetailPage = rawDateValue.toDate().toIso8601String();
          }

          return GestureDetector(
            onTap: () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => DetailPage(
                          date: dateForDetailPage,
                          detail: ds["Detail"] ?? "No details",
                          image: imageUrl,
                          location: ds["Location"] ?? "Unknown location",
                          name: ds["Name"] ?? "Unnamed Event",
                          price: ds["Price"]?.toString() ?? "N/A",
                          hallDocId: ds["id"] ?? "")));
            },
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20.0),
              child: Material(
                elevation: 2.0,
                borderRadius: BorderRadius.circular(12),
                color: Colors.white,
                child: Container(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: (imageUrl.isNotEmpty)
                                  ? Image.network(
                                      imageUrl,
                                      height: 180,
                                      width: double.infinity,
                                      fit: BoxFit.cover,
                                      loadingBuilder: (BuildContext context,
                                          Widget child,
                                          ImageChunkEvent? loadingProgress) {
                                        if (loadingProgress == null) {
                                          return child;
                                        }
                                        return Container(
                                            height: 180,
                                            width: double.infinity,
                                            color: Colors.grey[200],
                                            child: const Center(
                                                child:
                                                    CircularProgressIndicator(
                                                        strokeWidth: 2.0)));
                                      },
                                      errorBuilder:
                                          (context, error, stackTrace) {
                                        return Container(
                                            height: 180,
                                            width: double.infinity,
                                            color: Colors.grey[300],
                                            child: const Center(
                                                child: Icon(Icons.broken_image,
                                                    size: 50,
                                                    color: Colors.grey)));
                                      },
                                    )
                                  : Container(
                                      height: 180,
                                      width: double.infinity,
                                      color: Colors.grey[200],
                                      child: const Center(
                                          child: Icon(Icons.image,
                                              size: 50, color: Colors.grey)),
                                    ),
                            ),
                            if (canShowDate && displayDateText.isNotEmpty)
                              Positioned(
                                left: 10.0,
                                top: 10.0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8.0, vertical: 4.0),
                                  decoration: BoxDecoration(
                                      color:
                                          Colors.white.withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: Text(
                                    displayDateText,
                                    style: const TextStyle(
                                        color: Colors.black87,
                                        fontSize: 14.0,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                              )
                          ],
                        ),
                        const SizedBox(height: 10.0),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  ds["Name"] ?? "Unnamed Hall",
                                  style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 20.0,
                                      fontWeight: FontWeight.bold),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(left: 8.0),
                                child: Text(
                                  "RM ${ds["Price"]?.toString() ?? "N/A"}",
                                  style: const TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 20.0,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6.0),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4.0),
                          child: Row(children: [
                            const Icon(Icons.location_on_outlined,
                                size: 18.0, color: Colors.black54),
                            const SizedBox(width: 5.0),
                            Expanded(
                              child: Text(
                                ds["Location"] ?? "Unknown location",
                                style: const TextStyle(
                                    color: Colors.black54, fontSize: 16.0),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ]),
                        )
                      ]),
                ),
              ),
            ),
          );
        });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final screenWidth = MediaQuery.of(context).size.width;

    bool isAppStillLoading = _isLoadingLocation ||
        _isLoadingUserDetails ||
        (_isLoadingHalls && _allHallsData.isEmpty);

    // Category list for the home filter row
    final categories = [
      ("Music", "images/musical.png", "Music"),
      ("Conference", "images/conference.png", "Conference"),
      ("Party", "images/confetti.png", "Party"),
      ("Wedding", "images/wedding_rings.png", "Wedding"),
    ];

    if (isAppStillLoading &&
        _currentUser == null &&
        _authStream.isBroadcast == false) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Container(
        width: screenWidth,
        height: screenHeight,
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [
                  AppColors.gradientTop,
                  AppColors.surfaceMuted,
                  AppColors.surface,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight)),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 0.0),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.location_on_outlined,
                                color: Colors.black87),
                            const SizedBox(width: 5.0),
                            Flexible(
                              child: Text(
                                _isLoadingLocation
                                    ? "Locating..."
                                    : (_currentCity ?? "N/A"),
                                style: const TextStyle(
                                    color: Colors.black87,
                                    fontSize: 18.0,
                                    fontWeight: FontWeight.w500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // REMOVED: Login/Sign Up Button was here
                    ],
                  ),
              const SizedBox(height: 25.0),
              Text(
                "Hello, ${_isLoadingUserDetails ? "" : (_currentUser?.displayName?.split(' ').first ?? _displayNameFromSharedPref?.split(' ').first ?? "Guest")}",
                style: const TextStyle(
                    color: Colors.black,
                    fontSize: 32.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12.0),
              if (!_searchActive) _buildHallLocationSummary(),
              const SizedBox(height: 20.0),
              TextField(
                controller: _searchController,
                cursorColor: AppColors.primary,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 15,
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.textSecondary,
                    size: 22,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: AppColors.border.withValues(alpha: 0.65),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: AppColors.border.withValues(alpha: 0.5),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: const BorderSide(
                      color: AppColors.primary,
                      width: 1.2,
                    ),
                  ),
                  hintText: "Search halls, locations, categories...",
                  hintStyle: TextStyle(
                    color: AppColors.textSecondary.withValues(alpha: 0.75),
                    fontSize: 15,
                  ),
                ),
              ),
              const SizedBox(height: 25.0),
              _searchActive
                  ? (_tempSearchStore.isEmpty &&
                          _searchController.text.isNotEmpty
                      ? Center(
                          child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 30.0),
                          child: Text(
                              "No results found for '${_searchController.text}'",
                              style: const TextStyle(fontSize: 16)),
                        ))
                      : ListView.builder(
                          padding: EdgeInsets.zero,
                          primary: false,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _tempSearchStore.length,
                          itemBuilder: (context, index) {
                            return buildResultCard(_tempSearchStore[index]);
                          },
                        ))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Categories",
                          style: TextStyle(
                              color: Colors.black87,
                              fontSize: 20.0,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 15.0),
                        // Room for Material shadow + text scaling; avoid ListView viewport clipping.
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8.0),
                          child: SizedBox(
                            height: 124,
                            child: ListView.separated(
                              clipBehavior: Clip.none,
                              scrollDirection: Axis.horizontal,
                              padding: EdgeInsets.zero,
                              itemCount: categories.length,
                              physics: const BouncingScrollPhysics(),
                              separatorBuilder: (context, index) =>
                                  const SizedBox(width: 12),
                              itemBuilder: (context, index) {
                                final c = categories[index];
                                return buildCategoryCard(c.$1, c.$2, c.$3);
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 25.0),
                        Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: const [
                              Text(
                                "Available Halls",
                                style: TextStyle(
                                    color: Colors.black87,
                                    fontSize: 20.0,
                                    fontWeight: FontWeight.bold),
                              ),
                              // NOTE: Wire up "See all" navigation when a full list screen exists
                            ],
                        ),
                        const SizedBox(height: 10.0),
                        _allHallsWidget(),
                      ],
                    ),
              const SizedBox(height: 30.0),
            ],
          ),
        ),
      ),
    ),
    ),
    );
  }

  Widget buildCategoryCard(
      String categoryName, String imagePath, String categoryValueForFilter) {
    return SizedBox(
      width: 96,
      child: GestureDetector(
        onTap: () {
          Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => CategoriesEvent(
                  eventcategory: categoryValueForFilter,
                ),
              ));
        },
        child: Material(
          clipBehavior: Clip.antiAlias,
          elevation: 2.0,
          borderRadius: BorderRadius.circular(12),
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 8.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset(
                  imagePath,
                  height: 28,
                  width: 28,
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) {
                    return const Icon(Icons.category_outlined,
                        size: 28, color: Colors.grey);
                  },
                ),
                const SizedBox(height: 8.0),
                Text(
                  categoryName,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontSize: 12.0,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                )
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildResultCard(Map<String, dynamic> data) {
    String name = data["Name"] ?? "Unnamed Hall";
    String price = data["Price"]?.toString() ?? "N/A";
    String location = data["Location"] ?? "Unknown";
    String imageUrl = data["Image"] as String? ?? "";
    String detail = data["Detail"] ?? "No details";

    String dateForDetailPage = "";
    dynamic rawDateValueFromResultCard = data["ListingDate"];

    if (rawDateValueFromResultCard is String) {
      dateForDetailPage = rawDateValueFromResultCard;
    } else if (rawDateValueFromResultCard is Timestamp) {
      dateForDetailPage = rawDateValueFromResultCard.toDate().toIso8601String();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 15.0),
      child: GestureDetector(
        onTap: () {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => DetailPage(
                        detail: detail,
                        image: imageUrl,
                        name: name,
                        price: price,
                        date: dateForDetailPage,
                        location: location,
                        hallDocId: data["id"]?.toString() ?? "",
                      )));
        },
        child: Material(
          elevation: 2.0,
          borderRadius: BorderRadius.circular(12.0),
          color: Colors.white,
          child: Container(
            padding: const EdgeInsets.all(10.0),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8.0),
                  child: (imageUrl.isNotEmpty)
                      ? Image.network(
                          imageUrl,
                          height: 75,
                          width: 75,
                          fit: BoxFit.cover,
                          loadingBuilder: (BuildContext context, Widget child,
                              ImageChunkEvent? loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                                height: 75,
                                width: 75,
                                color: Colors.grey[200],
                                child: const Center(
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2.0)));
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                                height: 75,
                                width: 75,
                                color: Colors.grey[300],
                                child: const Center(
                                    child: Icon(Icons.broken_image,
                                        size: 24, color: Colors.grey)));
                          },
                        )
                      : Container(
                          height: 75,
                          width: 75,
                          color: Colors.grey[200],
                          child: const Center(
                              child: Icon(Icons.image,
                                  size: 24, color: Colors.grey)),
                        ),
                ),
                const SizedBox(width: 15.0),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                            color: Colors.black87,
                            fontSize: 18.0,
                            fontWeight: FontWeight.bold),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5.0),
                      Text(
                        location,
                        style: const TextStyle(
                            color: Colors.black54, fontSize: 14.0),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 5.0),
                      Text(
                        "RM $price",
                        style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 16.0,
                            fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
