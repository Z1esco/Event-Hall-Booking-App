/// Shared utility helpers for hall data.
///
/// Centralises logic that was previously duplicated across
/// [Home], [CategoriesHall], [DetailPage], and [RequestBookingPage].
class HallUtils {
  HallUtils._(); // prevent instantiation

  /// Extracts a list of image URLs from a hall Firestore document map.
  ///
  /// Handles both the modern multi-image `images` list and the legacy
  /// single-image `image` string field for backward compatibility.
  static List<String> extractImages(Map<String, dynamic> data) {
    final raw = data['images'];
    if (raw is List) {
      final urls =
          raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      if (urls.isNotEmpty) return urls;
    }

    final fallback = data['image']?.toString() ?? '';
    if (fallback.isNotEmpty) return [fallback];
    return const [];
  }
}
