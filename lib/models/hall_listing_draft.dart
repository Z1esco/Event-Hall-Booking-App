// Draft hall data collected during "Become a host" (Airbnb-style flow).
// Stored on HostApplication as a nested map in Firestore.

class HallListingDraft {
  final String hallType;
  final double? latitude;
  final double? longitude;
  /// Human-readable location / address near the pin
  final String placeAddress;
  final int toiletCount;
  final int prayerRoomCount;
  final int maxGuests;
  final List<String> amenities;
  final List<String> photoUrls;
  final String hallTitle;
  final List<String> highlights;
  final String hallDescription;
  final double weekdayPriceRm;
  final double weekendPriceRm;

  const HallListingDraft({
    required this.hallType,
    this.latitude,
    this.longitude,
    required this.placeAddress,
    required this.toiletCount,
    required this.prayerRoomCount,
    required this.maxGuests,
    required this.amenities,
    required this.photoUrls,
    required this.hallTitle,
    required this.highlights,
    required this.hallDescription,
    required this.weekdayPriceRm,
    required this.weekendPriceRm,
  });

  Map<String, dynamic> toMap() {
    return {
      'hallType': hallType,
      'latitude': latitude,
      'longitude': longitude,
      'placeAddress': placeAddress,
      'toiletCount': toiletCount,
      'prayerRoomCount': prayerRoomCount,
      'maxGuests': maxGuests,
      'amenities': amenities,
      'photoUrls': photoUrls,
      'hallTitle': hallTitle,
      'highlights': highlights,
      'hallDescription': hallDescription,
      'weekdayPriceRm': weekdayPriceRm,
      'weekendPriceRm': weekendPriceRm,
    };
  }

  /// Returns null if [raw] is missing or not a valid map.
  static HallListingDraft? maybeFromMap(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map.isEmpty) return null;
    return HallListingDraft(
      hallType: map['hallType']?.toString() ?? '',
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      placeAddress: map['placeAddress']?.toString() ?? '',
      toiletCount: (map['toiletCount'] as num?)?.round() ?? 0,
      prayerRoomCount: (map['prayerRoomCount'] as num?)?.round() ?? 0,
      maxGuests: (map['maxGuests'] as num?)?.round() ?? 0,
      amenities: List<String>.from(map['amenities'] ?? []),
      photoUrls: List<String>.from(map['photoUrls'] ?? []),
      hallTitle: map['hallTitle']?.toString() ?? '',
      highlights: List<String>.from(map['highlights'] ?? []),
      hallDescription: map['hallDescription']?.toString() ?? '',
      weekdayPriceRm: (map['weekdayPriceRm'] as num?)?.toDouble() ?? 0,
      weekendPriceRm: (map['weekendPriceRm'] as num?)?.toDouble() ?? 0,
    );
  }

}

