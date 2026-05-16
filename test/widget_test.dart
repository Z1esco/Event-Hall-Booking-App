import 'package:eventbookingapp/models/booking_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('BookingRequest serializes inclusive requested date ranges', () {
    final request = BookingRequest(
      hallId: 'hall-1',
      hallName: 'Grand Hall',
      hallImage: '',
      hostId: 'host-1',
      hostName: 'Host',
      userId: 'user-1',
      userName: 'Guest',
      userEmail: 'guest@example.com',
      userPhone: '+60123456789',
      requestedDate: '2026-06-10',
      requestedEndDate: '2026-06-12',
      numberOfGuests: 10,
      eventType: 'Wedding',
      totalAmount: 900,
      requestedAt: DateTime.utc(2026, 6, 1),
    );

    expect(request.toMap()['requestedDates'], [
      '2026-06-10',
      '2026-06-11',
      '2026-06-12',
    ]);
  });
}
