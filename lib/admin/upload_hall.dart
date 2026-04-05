import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/database.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:random_string/random_string.dart';
import 'package:eventbookingapp/theme/app_colors.dart';

class UploadHallScreen extends StatefulWidget {
  final String? adminDocId;
  final Map<String, dynamic>? adminDetails;

  const UploadHallScreen({
    super.key,
    this.adminDocId,
    this.adminDetails,
  });

  @override
  State<UploadHallScreen> createState() => _UploadHallScreenState();
}

class _UploadHallScreenState extends State<UploadHallScreen> {
  final TextEditingController namecontroller = TextEditingController();
  final TextEditingController pricecontroller = TextEditingController();
  final TextEditingController detailcontroller = TextEditingController();
  final TextEditingController locationcontroller = TextEditingController();

  final List<String> hallCategories = [
    "Conference",
    "Wedding",
    "Party",
    "Music"
  ];
  String? selectedCategoryValue;

  final ImagePicker _picker = ImagePicker();
  File? selectedImage;
  bool _isUploading = false;

  DateTime selectedDate = DateTime.now();
  TimeOfDay selectedTime = const TimeOfDay(hour: 10, minute: 00);

  @override
  void dispose() {
    namecontroller.dispose();
    pricecontroller.dispose();
    detailcontroller.dispose();
    locationcontroller.dispose();
    super.dispose();
  }

  Future<void> _getImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      setState(() {
        selectedImage = File(image.path);
      });
    } else {
      debugPrint('No image selected.');
    }
  }

  Future<void> _pickDate() async {
    final DateTime? pickedDate = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime(DateTime.now().year + 5),
    );
    if (pickedDate != null && pickedDate != selectedDate) {
      setState(() {
        selectedDate = pickedDate;
      });
    }
  }

  String _formatTimeOfDay(TimeOfDay time) {
    final now = DateTime.now();
    final dateTime =
        DateTime(now.year, now.month, now.day, time.hour, time.minute);
    return DateFormat('hh:mm a').format(dateTime);
  }

  Future<void> _pickTime() async {
    final TimeOfDay? pickedTime = await showTimePicker(
      context: context,
      initialTime: selectedTime,
    );
    if (pickedTime != null && pickedTime != selectedTime) {
      setState(() {
        selectedTime = pickedTime;
      });
    }
  }

  Future<void> _uploadHallDetails() async {
    setState(() {
      _isUploading = true;
    });

    if (widget.adminDocId == null || widget.adminDetails == null) {
      debugPrint(
          "UPLOAD ABORTED: Admin details not provided to UploadHallScreen.");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text("Admin information missing. Cannot upload.")));
        setState(() {
          _isUploading = false;
        });
      }
      return;
    }

    String adminUsername = widget.adminDetails!['username'] ?? 'Unknown Admin';
    debugPrint(
        "UPLOAD INFO: Proceeding with hall data preparation and upload by Admin: $adminUsername (Doc ID: ${widget.adminDocId})");

    if (!_validateInputs()) {
      setState(() {
        _isUploading = false;
      });
      return;
    }

    if (selectedImage == null) {
      debugPrint("UPLOAD ABORTED: selectedImage is null.");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text("Please select an image for the hall.")));
        setState(() {
          _isUploading = false;
        });
      }
      return;
    }

    String imageUrl = "";
    try {
      final String imageFileName =
          '${randomAlphaNumeric(10)}_${DateTime.now().millisecondsSinceEpoch}';
      Reference firebaseStorageRef = FirebaseStorage.instance
          .ref()
          .child("hall_images")
          .child(widget.adminDocId ?? "admin")
          .child(imageFileName);
      final UploadTask task = firebaseStorageRef.putFile(selectedImage!);
      var taskSnapshot = await task;
      imageUrl = await taskSnapshot.ref.getDownloadURL();
      debugPrint("Hall image uploaded: $imageUrl");
    } catch (e) {
      debugPrint("Error uploading hall image: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: Colors.redAccent,
            content: Text("Hall image upload failed: ${e.toString()}")));
      }
      setState(() {
        _isUploading = false;
      });
      return;
    }

    if (imageUrl.isNotEmpty) {
      String hallId = randomAlphaNumeric(10);
      String firstLetterSearchKey = namecontroller.text.isNotEmpty
          ? namecontroller.text.substring(0, 1).toUpperCase()
          : "";

      Map<String, dynamic> hallDetailsMap = {
        "Image": imageUrl,
        "Name": namecontroller.text.trim(),
        "Price": pricecontroller.text.trim(),
        "Category": selectedCategoryValue,
        "SearchKey": firstLetterSearchKey,
        "Location": locationcontroller.text.trim(),
        "Detail": detailcontroller.text.trim(),
        "UpdatedName": namecontroller.text.trim().toUpperCase(),
        "ListingDate": DateFormat('yyyy-MM-dd').format(selectedDate),
        "ListingTime": _formatTimeOfDay(selectedTime),
        "Timestamp": FieldValue.serverTimestamp(),
        "UploadedByAdminDocId": widget.adminDocId,
        "UploadedByAdminUsername": adminUsername,
        "bookedDates": [], // For transaction-based booking system
      };

      try {
        debugPrint(
            "UPLOAD INFO: Attempting to add hall to Firestore with ID: $hallId by Admin: $adminUsername");
        await DatabaseMethods().addHall(hallDetailsMap, hallId);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            backgroundColor: Colors.green,
            content: Text(
              "Hall Uploaded Successfully!",
              style: TextStyle(fontSize: 18.0),
            )));
        _clearForm();
      } catch (e) {
        debugPrint(
            "Error saving hall details to Firestore (after DatabaseMethods().addHall call): $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              backgroundColor: Colors.redAccent,
              content: Text("Failed to save hall details: ${e.toString()}")));
        }
      } finally {
        if (mounted) {
          setState(() {
            _isUploading = false;
          });
        }
      }
    } else {
      debugPrint("UPLOAD WARNING: imageUrl is empty, Firestore save skipped.");
      if (mounted) {
        setState(() {
          _isUploading = false;
        });
      }
    }
  }

  bool _validateInputs() {
    if (selectedImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text("Please select a hall image.")));
      return false;
    }
    if (namecontroller.text.trim().isEmpty ||
        pricecontroller.text.trim().isEmpty ||
        locationcontroller.text.trim().isEmpty ||
        detailcontroller.text.trim().isEmpty ||
        selectedCategoryValue == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          backgroundColor: Colors.redAccent,
          content: Text("Please fill all required fields for the hall.")));
      return false;
    }
    return true;
  }

  void _clearForm() {
    setState(() {
      namecontroller.clear();
      pricecontroller.clear();
      detailcontroller.clear();
      locationcontroller.clear();
      selectedCategoryValue = null;
      selectedImage = null;
      selectedDate = DateTime.now();
      selectedTime = const TimeOfDay(hour: 10, minute: 00);
    });
  }

  @override
  Widget build(BuildContext context) {
    String adminDisplay =
        widget.adminDetails?['username'] ?? widget.adminDocId ?? 'Admin';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          "Upload Hall (Admin: $adminDisplay)",
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_outlined),
          onPressed: () => Navigator.pop(context),
        ),
        elevation: 1,
      ),
      body: SingleChildScrollView(
        child: Container(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 10.0),
              if (widget.adminDocId != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10.0),
                  child: Text(
                    "Uploading as: ${widget.adminDetails?['username'] ?? widget.adminDocId}",
                    style: TextStyle(
                        fontStyle: FontStyle.italic, color: Colors.grey[700]),
                  ),
                ),
              Center(
                child: GestureDetector(
                  onTap: _getImage,
                  child: Container(
                    height: 150,
                    width: 150,
                    decoration: BoxDecoration(
                        border: Border.all(color: Colors.black45, width: 1.5),
                        borderRadius: BorderRadius.circular(15)),
                    child: selectedImage != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.file(
                              selectedImage!,
                              height: 150,
                              width: 150,
                              fit: BoxFit.cover,
                            ),
                          )
                        : const Icon(Icons.camera_alt_outlined,
                            size: 50, color: Colors.black54),
                  ),
                ),
              ),
              const SizedBox(height: 30.0),
              const Text(
                "Hall Name",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: namecontroller,
                  decoration: const InputDecoration(
                      border: InputBorder.none, hintText: "Enter Hall Name"),
                ),
              ),
              const SizedBox(height: 20.0),
              const Text(
                "Price Per Day",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: pricecontroller,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      border: InputBorder.none, hintText: "e.g., 1000.00"),
                ),
              ),
              const SizedBox(height: 20.0),
              const Text(
                "Hall Location",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: locationcontroller,
                  decoration: const InputDecoration(
                      border: InputBorder.none, hintText: "Enter Location"),
                ),
              ),
              const SizedBox(height: 20.0),
              const Text(
                "Select Hall Category",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8.0),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 15.0),
                width: MediaQuery.of(context).size.width,
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    items: hallCategories
                        .map((item) => DropdownMenuItem(
                            value: item,
                            child: Text(
                              item,
                              style: const TextStyle(
                                  fontSize: 16.0, color: Colors.black87),
                            )))
                        .toList(),
                    onChanged: ((newValue) => setState(() {
                          selectedCategoryValue = newValue;
                        })),
                    dropdownColor: Colors.white,
                    hint: const Text("Select Category",
                        style: TextStyle(color: Colors.black54)),
                    iconSize: 30,
                    icon: const Icon(Icons.arrow_drop_down,
                        color: Colors.black54),
                    value: selectedCategoryValue,
                  ),
                ),
              ),
              const SizedBox(height: 20.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                      onTap: _pickDate,
                      child: const Row(
                        children: [
                          Icon(Icons.calendar_month,
                              color: AppColors.primary, size: 28.0),
                          SizedBox(width: 8),
                          Text("Listing Date",
                              style: TextStyle(
                                  color: AppColors.primary, fontSize: 16)),
                        ],
                      )),
                  Text(
                    DateFormat('dd MMM yyyy').format(selectedDate),
                    style: const TextStyle(
                        color: Colors.black,
                        fontSize: 18.0,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const SizedBox(height: 15.0),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  GestureDetector(
                      onTap: _pickTime,
                      child: const Row(
                        children: [
                          Icon(Icons.alarm,
                              color: AppColors.primary, size: 28.0),
                          SizedBox(width: 8),
                          Text("Listing Time",
                              style: TextStyle(
                                  color: AppColors.primary, fontSize: 16)),
                        ],
                      )),
                  Text(
                    _formatTimeOfDay(selectedTime),
                    style: const TextStyle(
                        color: Colors.black,
                        fontSize: 18.0,
                        fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const SizedBox(height: 20.0),
              const Text(
                "Hall Detail",
                style: TextStyle(
                    color: Colors.black,
                    fontSize: 20.0,
                    fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 8.0),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 15.0, vertical: 5.0),
                decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(10)),
                child: TextField(
                  controller: detailcontroller,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: "Describe the hall, facilities, capacity..."),
                ),
              ),
              const SizedBox(height: 30.0),
              GestureDetector(
                onTap: _isUploading ? null : _uploadHallDetails,
                child: Center(
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                        color: _isUploading
                            ? Colors.grey
                            : AppColors.primary,
                        borderRadius: BorderRadius.circular(10)),
                    width: MediaQuery.of(context).size.width * 0.7,
                    child: Center(
                      child: _isUploading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text(
                              "Upload Hall",
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20.0,
                                  fontWeight: FontWeight.bold),
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20.0),
            ],
          ),
        ),
      ),
    );
  }
}
