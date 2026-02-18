import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/pages/categories_event.dart';
import 'package:eventbookingapp/pages/detail_page.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:async';

import 'package:eventbookingapp/pages/profile.dart';
import 'package:eventbookingapp/pages/signup.dart';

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
      Position position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.best);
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
              padding: EdgeInsets.all(20.0),
              child: CircularProgressIndicator()));
    }

    if (!_isLoadingHalls && _allHallsData.isEmpty) {
      return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 30.0, horizontal: 20.0),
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
            padding: const EdgeInsets.symmetric(vertical: 30.0, horizontal: 20.0),
            child: Text(
                isFilteredByCity
                    ? 'No halls match the current criteria in $_currentCity.'
                    : 'No halls available to display currently.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16.0)),
          ));
    }

    return ListView.builder(
        padding: const EdgeInsets.only(right: 20.0),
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
                          price: ds["Price"]?.toString() ?? "N/A")));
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
                                  if (loadingProgress == null)
                                    return child;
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
                                      color: Colors.white.withOpacity(0.9),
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
                                      color: Color(0xff6351ec),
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

    if (isAppStillLoading &&
        _currentUser == null &&
        _authStream.isBroadcast == false) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      body: Container(
        padding: const EdgeInsets.only(top: 50.0, left: 20.0),
        width: screenWidth,
        height: screenHeight,
        decoration: const BoxDecoration(
            gradient: LinearGradient(
                colors: [Color(0xffe3e6ff), Color(0xfff1f3ff), Colors.white],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight)),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 20.0),
                child: Row(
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
              ),
              const SizedBox(height: 25.0),
              Text(
                "Hello, ${_isLoadingUserDetails ? "" : (_currentUser?.displayName?.split(' ').first ?? _displayNameFromSharedPref?.split(' ').first ?? "Guest")}",
                style: const TextStyle(
                    color: Colors.black,
                    fontSize: 32.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8.0),
              Text(
                _getSubtitleBasedOnCity(),
                style: const TextStyle(
                    color: Color(0xff6351ec),
                    fontSize: 22.0,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20.0),
              Container(
                margin: const EdgeInsets.only(right: 20.0),
                padding: const EdgeInsets.symmetric(horizontal: 15.0),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.15),
                        spreadRadius: 1,
                        blurRadius: 5,
                        offset: const Offset(0, 2),
                      )
                    ]),
                child: TextField(
                  controller: _searchController,
                  decoration: const InputDecoration(
                      icon: Icon(Icons.search_outlined, color: Colors.grey),
                      border: InputBorder.none,
                      hintText: "Search halls, locations, categories...",
                      hintStyle: TextStyle(color: Colors.grey)),
                ),
              ),
              const SizedBox(height: 25.0),
              _searchActive
                  ? (_tempSearchStore.isEmpty &&
                  _searchController.text.isNotEmpty
                  ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        vertical: 30.0, horizontal: 20.0),
                    child: Text(
                        "No results found for '${_searchController.text}'",
                        style: const TextStyle(fontSize: 16)),
                  ))
                  : ListView.builder(
                padding: const EdgeInsets.only(right: 20.0),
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
                  SizedBox(
                    height: 110,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        buildCategoryCard(
                            "Music", "images/musical.png", "Music"),
                        buildCategoryCard("Conference",
                            "images/conference.png", "Conference"),
                        buildCategoryCard(
                            "Party", "images/confetti.png", "Party"),
                        buildCategoryCard("Wedding",
                            "images/wedding_rings.png", "Wedding"),
                        const SizedBox(width: 20.0),
                      ],
                    ),
                  ),
                  const SizedBox(height: 25.0),
                  Padding(
                    padding: const EdgeInsets.only(right: 20.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          "Nearby Halls",
                          style: TextStyle(
                              color: Colors.black87,
                              fontSize: 20.0,
                              fontWeight: FontWeight.bold),
                        ),
                        TextButton(
                          onPressed: () {
                            print("See all halls tapped");
                          },
                          child: const Text(
                            "See all",
                            style: TextStyle(
                                color: Color(0xff6351ec),
                                fontSize: 16.0,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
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
    );
  }

  String _getSubtitleBasedOnCity() {
    if (_isLoadingLocation) return "Finding available halls...";
    if (_currentCity != null &&
        _currentCity != "Permission Denied" &&
        _currentCity != "City not found" &&
        !_currentCity!.startsWith("Error")) {
      return "Halls available in $_currentCity.";
    }
    return "Explore halls and venues.";
  }

  Widget buildCategoryCard(
      String categoryName, String imagePath, String categoryValueForFilter) {
    return Padding(
      padding: const EdgeInsets.only(right: 15.0, bottom: 2),
      child: GestureDetector(
        onTap: () {
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) =>
                      CategoriesEvent(eventcategory: categoryValueForFilter)));
        },
        child: SizedBox(
          width: 110,
          child: Material(
            elevation: 2.0,
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Image.asset(
                    imagePath,
                    height: 35,
                    width: 35,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(Icons.category_outlined,
                          size: 35, color: Colors.grey);
                    },
                  ),
                  const SizedBox(height: 10.0),
                  Text(
                    categoryName,
                    style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 14.0,
                        fontWeight: FontWeight.w500),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  )
                ],
              ),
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
                            color: Color(0xff6351ec),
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