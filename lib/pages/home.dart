// ===========================================================================
// Home screen
// - Shows nearby halls, categories, and search
// - Uses location and Firestore data to personalize content
// ===========================================================================

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:eventbookingapp/pages/categories_hall.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/theme/app_colors.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/user_display.dart';
import 'package:flutter/material.dart';
import 'package:eventbookingapp/widgets/skeleton_loading.dart';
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
    _authStream.listen((user) {
      _currentUser = user;
      _loadUserDetails();
    });
    _onViewLoad();
    // Listen to changes in the search text field to trigger our debounced search function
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

  // Loads the user's display name from local device storage (Shared Preferences)
  // This allows the greeting to render instantly without waiting for a network request.
  Future<void> _loadUserDetails() async {
    setState(() => _isLoadingUserDetails = true);

    // Local fallback
    final localName = await SharedpreferenceHelper().getUserName();

    // Try Firestore Username for the signed-in user
    String? username;
    try {
      username = await UserDisplay.preferredUsernameForCurrentUser();
    } catch (_) {
      username = null;
    }

    _displayNameFromSharedPref = username ?? localName;

    if (mounted) {
      setState(() => _isLoadingUserDetails = false);
    }
  }

  // Requests location permissions from the OS and uses reverse-geocoding
  // to translate the user's current GPS coordinates into a human-readable city name.
  Future<void> _getCurrentCity() async {
    setState(() => _isLoadingLocation = true);
    try {
      final LocationPermission permission =
          await Geolocator.requestPermission();
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() => _currentCity = 'Location unavailable');
        }
        return;
      }

      final Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
        ),
      );

      final List<Placemark> placemarks =
          await placemarkFromCoordinates(position.latitude, position.longitude);

      if (mounted) {
        if (placemarks.isNotEmpty) {
          setState(() => _currentCity = placemarks.first.locality ?? 'City');
        } else {
          setState(() => _currentCity = 'City not found');
        }
      }
    } catch (e) {
      debugPrint('[Home] Error getting city: $e');
      if (mounted) {
        setState(() => _currentCity = 'Location error');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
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
        debugPrint('--- Firestore Snapshot Received ---');
        _allHallsData = snapshot.docs.map((doc) {
          var data = doc.data();
          data['id'] = doc.id;
          return data;
        }).toList();

        if (_searchActive && _searchController.text.isNotEmpty) {
          _initiateSearch(_searchController.text);
        }
        setState(() => _isLoadingHalls = false);
        debugPrint('--- Finished Processing Snapshot ---');
      }
    }, onError: (error) {
      debugPrint('Error in _hallStream listener: $error');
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
          String name = hall['name']?.toString().toLowerCase() ?? '';
          String location = hall['location']?.toString().toLowerCase() ?? '';
          String category = hall['category']?.toString().toLowerCase() ?? '';
          return name.contains(query.toLowerCase()) ||
              location.contains(query.toLowerCase()) ||
              category.contains(query.toLowerCase());
        }).toList();
      });
    }
  }

  List<String> _extractHallImages(Map<String, dynamic> data) {
    final raw = data['images'];
    if (raw is List) {
      final list = raw
          .whereType<dynamic>()
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) return list;
    }

    final fallback = data['image']?.toString() ?? '';
    if (fallback.isNotEmpty) return [fallback];
    return const [];
  }

  Widget _allHallsWidget() {
    if (_isLoadingHalls && _allHallsData.isEmpty) {
      return const SkeletonHallList(count: 2);
    }

    if (!_isLoadingHalls && _allHallsData.isEmpty) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.symmetric(vertical: 30.0),
        child: Text(
          'No halls available at the moment. Check back later!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 16.0),
        ),
      ));
    }

    List<Map<String, dynamic>> displayHalls = _allHallsData;
    if (_currentCity != null &&
        _currentCity != 'Permission Denied' &&
        _currentCity != 'City not found' &&
        !_currentCity!.startsWith('Error:')) {
      List<Map<String, dynamic>> cityHalls = _allHallsData
          .where((hall) => hall['location'] == _currentCity)
          .toList();
      if (cityHalls.isNotEmpty) {
        displayHalls = cityHalls.take(5).toList();
      } else {
        displayHalls = _allHallsData.take(5).toList();
      }
    } else {
      displayHalls = _allHallsData.take(5).toList();
    }

    if (displayHalls.isEmpty && !_isLoadingHalls) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.symmetric(vertical: 30.0),
        child: Text('No halls available to display currently.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 16.0)),
      ));
    }

    return ListView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: displayHalls.length,
        itemBuilder: (context, index) {
          Map<String, dynamic> ds = displayHalls[index];
          final imageUrls = _extractHallImages(ds);
          final imageUrl = imageUrls.isNotEmpty ? imageUrls.first : '';

          String displayDateText = '';
          bool canShowDate = false;
          dynamic rawDateValue = ds['ListingDate'];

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

          String dateForDetailPage = '';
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
                          detail: ds['detail'] ?? 'No details',
                          image: imageUrl,
                          location: ds['location'] ?? 'Unknown location',
                          name: ds['name'] ?? 'Unnamed Event',
                          price: ds['price']?.toString() ?? 'N/A',
                          hallDocId: ds['id'] ?? '')));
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
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => DetailPage(
                                        detail: ds['detail'] ?? 'No details',
                                        image: imageUrl,
                                        name: ds['name'] ?? 'Unnamed Hall',
                                        price: ds['price']?.toString() ?? 'N/A',
                                        date: dateForDetailPage,
                                        location: ds['location'] ??
                                            'Unknown location',
                                        hallDocId: ds['id']?.toString() ?? '',
                                      ),
                                    ),
                                  );
                                },
                                child: (imageUrl.isNotEmpty)
                                    ? Image.network(
                                        imageUrl,
                                        height: 180,
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        loadingBuilder:
                                            (context, child, loadingProgress) {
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
                                                  child: Icon(
                                                      Icons.broken_image,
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
                                  ds['name'] ?? 'Unnamed Hall',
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
                                  "RM ${ds["price"]?.toString() ?? "N/A"}",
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
                                ds['location'] ?? 'Unknown location',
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
    final colorScheme = Theme.of(context).colorScheme;

    bool isAppStillLoading = _isLoadingLocation ||
        _isLoadingUserDetails ||
        (_isLoadingHalls && _allHallsData.isEmpty);

    // Category list for the home filter row
    final categories = [
      ('Music', 'images/musical.png', 'Music'),
      ('Conference', 'images/conference.png', 'Conference'),
      ('Party', 'images/confetti.png', 'Party'),
      ('Wedding', 'images/wedding_rings.png', 'Wedding'),
    ];

    if (isAppStillLoading &&
        _currentUser == null &&
        _authStream.isBroadcast == false) {
      return Scaffold(
        body: Container(
          width: screenWidth,
          height: screenHeight,
          decoration: const BoxDecoration(
              gradient: LinearGradient(colors: [
            Color(0xFFFBFAF8),
            Color(0xFFF3F0EC),
            Color(0xFFEDE9E4),
          ], begin: Alignment.topLeft, end: Alignment.bottomRight)),
          child: const SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20.0, 16.0, 20.0, 0.0),
              child: SingleChildScrollView(
                child: SkeletonHomePage(),
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: Container(
        width: screenWidth,
        height: screenHeight,
        decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [
          Color(0xFFFBFAF8),
          Color(0xFFF3F0EC),
          Color(0xFFEDE9E4),
        ], begin: Alignment.topLeft, end: Alignment.bottomRight)),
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
                            Icon(Icons.location_on_outlined,
                                color: colorScheme.primary),
                            const SizedBox(width: 5.0),
                            Flexible(
                              child: Text(
                                _isLoadingLocation
                                    ? 'Locating...'
                                    : (_currentCity ?? 'N/A'),
                                style: TextStyle(
                                    color: colorScheme.onSurface,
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
                    style: TextStyle(
                        color: colorScheme.onSurface,
                        fontSize: 32.0,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12.0),
                  // Location summary removed.
                  const SizedBox(height: 20.0),
                  TextField(
                    controller: _searchController,
                    cursorColor: AppColors.primary,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 15,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: colorScheme.surfaceContainerLowest,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                      prefixIcon: Icon(
                        Icons.search_rounded,
                        color: colorScheme.primary,
                        size: 22,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide(
                          color: colorScheme.outlineVariant,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 2,
                        ),
                      ),
                      hintText: 'Search halls, locations, categories...',
                      hintStyle: TextStyle(
                        color: colorScheme.onSurfaceVariant,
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
                              padding:
                                  const EdgeInsets.symmetric(vertical: 30.0),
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
                              'Categories',
                              style: TextStyle(
                                  color: Colors.black87,
                                  fontSize: 20.0,
                                  fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 15.0),
                            // Room for Material shadow + text scaling; avoid ListView viewport clipping.
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 8.0),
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
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Available Halls',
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
                builder: (context) => CategoriesHall(
                  hallCategory: categoryValueForFilter,
                ),
              ));
        },
        child: Material(
          clipBehavior: Clip.antiAlias,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            side:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Padding(
            padding:
                const EdgeInsets.symmetric(horizontal: 10.0, vertical: 10.0),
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
    String name = data['name'] ?? 'Unnamed Hall';
    String price = data['price']?.toString() ?? 'N/A';
    String location = data['location'] ?? 'Unknown';
    final imageUrls = _extractHallImages(data);
    final imageUrl = imageUrls.isNotEmpty ? imageUrls.first : '';
    String detail = data['detail'] ?? 'No details';

    String dateForDetailPage = '';
    dynamic rawDateValueFromResultCard = data['ListingDate'];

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
                        hallDocId: data['id']?.toString() ?? '',
                      )));
        },
        child: Material(
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            side:
                BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(20.0),
          ),
          child: Container(
            padding: const EdgeInsets.all(12.0),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14.0),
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
                            hallDocId: data['id']?.toString() ?? '',
                          ),
                        ),
                      );
                    },
                    child: (imageUrl.isNotEmpty)
                        ? Image.network(
                            imageUrl,
                            height: 75,
                            width: 75,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, loadingProgress) {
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
                            fontSize: 17.0,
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
                        'RM $price',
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
