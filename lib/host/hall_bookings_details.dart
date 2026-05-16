import 'package:eventbookingapp/models/booking_request.dart';
import 'package:eventbookingapp/services/booking_request_service.dart';
import 'package:flutter/material.dart';

class HallBookingsDetailsPage extends StatelessWidget {
  const HallBookingsDetailsPage({
    super.key,
    required this.hallId,
    required this.hallName,
    required this.hostId,
  });

  final String hallId;
  final String hallName;
  final String hostId;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final service = BookingRequestService();

    return Scaffold(
      backgroundColor: colorScheme.surface,
      appBar: AppBar(
        backgroundColor: colorScheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(hallName),
      ),
      body: StreamBuilder<List<BookingRequest>>(
        stream: service.getHostRequests(hostId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return Center(
              child: CircularProgressIndicator(color: colorScheme.primary),
            );
          }

          final requests = (snapshot.data ?? <BookingRequest>[])
              .where((r) => r.hallId == hallId)
              .toList();

          final acceptedOrCompleted = requests
              .where((r) => r.status == 'approved' || r.status == 'completed')
              .toList();

          final int totalGuests = acceptedOrCompleted.fold<int>(
            0,
            (sum, r) => sum + r.numberOfGuests,
          );

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: colorScheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Booking summary',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('Total requests: ${requests.length}'),
                    Text('Accepted/Completed: ${acceptedOrCompleted.length}'),
                    Text('Total guests booked: $totalGuests'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (requests.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colorScheme.outlineVariant),
                  ),
                  child: Text(
                    'No booking requests for this hall yet.',
                    style: TextStyle(color: colorScheme.onSurfaceVariant),
                  ),
                )
              else
                ...requests.map(
                  (request) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  request.userName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: request.status == 'approved' ||
                                          request.status == 'completed'
                                      ? Colors.green.withValues(alpha: 0.12)
                                      : request.status == 'rejected'
                                          ? Colors.red.withValues(alpha: 0.12)
                                          : Colors.orange
                                              .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  request.status.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Booked date: ${request.requestedDateDisplay}'),
                          Text('Guests: ${request.numberOfGuests}'),
                          Text('Event type: ${request.eventType}'),
                          if ((request.hostResponseMessage ?? '').isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                'Host note: ${request.hostResponseMessage}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
