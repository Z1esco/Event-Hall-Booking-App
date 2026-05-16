import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:eventbookingapp/services/app_error_messages.dart';
import 'package:eventbookingapp/services/shared_pref.dart';
import 'package:eventbookingapp/services/system_log_service.dart';

class HostAvailabilityCalendar extends StatefulWidget {
  const HostAvailabilityCalendar({
    super.key,
    this.showBackButton = false,
  });

  final bool showBackButton;

  @override
  State<HostAvailabilityCalendar> createState() =>
      _HostAvailabilityCalendarState();
}

class _HostAvailabilityCalendarState extends State<HostAvailabilityCalendar> {
  late DateTime _focusedDay;
  late DateTime _selectedDay;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  RangeSelectionMode _rangeSelectionMode = RangeSelectionMode.toggledOff;
  Set<DateTime> _unavailableDates = {};
  Set<DateTime> _bookedDates = {};
  String? _hostId;
  List<_HostHallListing> _hallListings = [];
  String? _selectedHallId;
  bool _isLoading = true;
  int _hallSelectionToken = 0;
  final SystemLogService _logService = SystemLogService();

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  List<DateTime> _datesInRange(DateTime start, DateTime end) {
    final begin = _dateOnly(start);
    final finish = _dateOnly(end);
    final dates = <DateTime>[];
    for (var current = begin;
        !current.isAfter(finish);
        current = current.add(const Duration(days: 1))) {
      dates.add(current);
    }
    return dates;
  }

  void _clearCurrentRange() {
    _rangeStart = null;
    _rangeEnd = null;
    _rangeSelectionMode = RangeSelectionMode.toggledOff;
  }

  @override
  void initState() {
    super.initState();
    _focusedDay = DateTime.now();
    _selectedDay = DateTime.now();
    _loadHostData();
  }

  Future<void> _loadHostData() async {
    _hostId = await SharedpreferenceHelper().getUserId();
    if (_hostId != null) {
      await _loadHallListings();
      if (_selectedHallId != null) {
        await _loadUnavailableDates();
      }
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadHallListings() async {
    if (_hostId == null) return;

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('HallList')
          .where('ownerId', isEqualTo: _hostId)
          .get();

      final listings = snapshot.docs.map((doc) {
        final data = doc.data();
        final title = (data['name'] ?? 'Untitled Hall').toString();
        return _HostHallListing(id: doc.id, name: title);
      }).toList();

      if (!mounted) return;

      setState(() {
        _hallListings = listings;
        if (_hallListings.isEmpty) {
          _selectedHallId = null;
        } else if (_selectedHallId == null ||
            !_hallListings.any((h) => h.id == _selectedHallId)) {
          _selectedHallId = _hallListings.first.id;
        }
        _rangeStart = null;
        _rangeEnd = null;
        _rangeSelectionMode = RangeSelectionMode.toggledOff;
      });
    } catch (e) {
      debugPrint('Error loading hall listings: $e');
    }
  }

  Future<void> _loadUnavailableDates() async {
    final hallId = _selectedHallId;
    if (hallId == null) {
      if (mounted) {
        setState(() {
          _bookedDates = {};
          _unavailableDates = {};
        });
      }
      return;
    }

    final int requestToken = ++_hallSelectionToken;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('HallList')
          .doc(hallId)
          .get();

      if (!mounted ||
          requestToken != _hallSelectionToken ||
          hallId != _selectedHallId) {
        return;
      }

      if (doc.exists) {
        final rawDates = doc.data()?['unavailableDates'] as List? ?? [];
        final rawBookedDates = doc.data()?['bookedDates'] as List? ?? [];
        // 🔍 DEBUG: Log raw date strings to detect format issues
        debugPrint(
          '[HostAvailabilityCalendar] 🔍 Raw unavailableDates: $rawDates',
        );
        debugPrint(
          '[HostAvailabilityCalendar] 🔍 Raw bookedDates: $rawBookedDates',
        );
        if (!mounted) return;
        setState(() {
          _unavailableDates = rawDates
              .whereType<String>()
              .map((s) {
                try {
                  return DateTime.parse(s);
                } catch (parseError) {
                  debugPrint(
                    '[HostAvailabilityCalendar] 🔍 WARN: DateTime.parse failed '
                    'for unavailableDate "$s": $parseError',
                  );
                  // Fallback: try lenient parsing
                  final parts = s.split('-');
                  if (parts.length == 3) {
                    return DateTime(
                      int.parse(parts[0]),
                      int.parse(parts[1]),
                      int.parse(parts[2]),
                    );
                  }
                  rethrow;
                }
              })
              .map(_dateOnly)
              .toSet();
          _bookedDates = rawBookedDates
              .whereType<String>()
              .map((s) {
                try {
                  return DateTime.parse(s);
                } catch (parseError) {
                  debugPrint(
                    '[HostAvailabilityCalendar] 🔍 WARN: DateTime.parse failed '
                    'for bookedDate "$s": $parseError',
                  );
                  // Fallback: try lenient parsing
                  final parts = s.split('-');
                  if (parts.length == 3) {
                    return DateTime(
                      int.parse(parts[0]),
                      int.parse(parts[1]),
                      int.parse(parts[2]),
                    );
                  }
                  rethrow;
                }
              })
              .map(_dateOnly)
              .toSet();
        });
      } else if (mounted) {
        setState(() {
          _bookedDates = {};
          _unavailableDates = {};
        });
      }
    } catch (e) {
      debugPrint('Error loading unavailable dates: $e');
    }
  }

  Future<void> _toggleDateAvailability(DateTime start, DateTime end) async {
    if (_selectedHallId == null) return;

    final datesInRange = _datesInRange(start, end);
    final affectedDateStrings = datesInRange
        .map((d) => DateTime(d.year, d.month, d.day))
        .map((d) => d.toIso8601String().split('T').first)
        .toList();
    final allCurrentlyUnavailable =
        datesInRange.every(_unavailableDates.contains);

    try {
      if (allCurrentlyUnavailable) {
        for (final date in datesInRange) {
          _unavailableDates.remove(date);
        }
      } else {
        for (final date in datesInRange) {
          _unavailableDates.add(date);
        }
      }

      final dateStrings = _unavailableDates
          .map((d) => DateTime(d.year, d.month, d.day))
          .map((d) => d.toIso8601String().split('T').first)
          .toList();

      await FirebaseFirestore.instance
          .collection('HallList')
          .doc(_selectedHallId)
          .update({
        'unavailableDates': dateStrings,
      });

      await _logService.logAction(
        category: LogCategory.hall,
        action: allCurrentlyUnavailable
            ? 'hall_dates_marked_available'
            : 'hall_dates_marked_unavailable',
        performedBy: (_hostId ?? 'unknown'),
        details: {
          'hallId': _selectedHallId,
          'dates': affectedDateStrings,
        },
      );

      setState(() {});

      final hallName = _hallListings
          .firstWhere(
            (h) => h.id == _selectedHallId,
            orElse: () => const _HostHallListing(id: '', name: 'this hall'),
          )
          .name;

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              allCurrentlyUnavailable
                  ? 'Dates marked as available for $hallName'
                  : 'Dates marked as unavailable for $hallName',
            ),
            duration: const Duration(milliseconds: 1500),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppErrorMessages.forUser(e))),
        );
      }
    }
  }

  Future<void> _handleDayTap(DateTime selectedDay, DateTime focusedDay) async {
    final day = _dateOnly(selectedDay);

    // Prevent toggling booked dates
    if (_bookedDates.contains(day)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'This date is booked by a guest. Cannot toggle availability.'),
            duration: Duration(seconds: 2),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    final isRangeStartCancel =
        _rangeStart != null && _rangeEnd != null && isSameDay(day, _rangeStart);

    if (isRangeStartCancel) {
      setState(() {
        _selectedDay = day;
        _focusedDay = focusedDay;
      });
      await _toggleDateAvailability(_rangeStart!, _rangeEnd!);
      if (mounted) {
        setState(_clearCurrentRange);
      }
      return;
    }

    if (_unavailableDates.contains(day)) {
      setState(() {
        _selectedDay = day;
        _focusedDay = focusedDay;
      });
      await _toggleDateAvailability(day, day);
      return;
    }

    if (_rangeStart == null ||
        (_rangeStart != null && _rangeEnd != null) ||
        day.isBefore(_rangeStart!)) {
      setState(() {
        _selectedDay = day;
        _focusedDay = focusedDay;
        _rangeStart = day;
        _rangeEnd = null;
        _rangeSelectionMode = RangeSelectionMode.toggledOn;
      });
      return;
    }

    setState(() {
      _selectedDay = day;
      _focusedDay = focusedDay;
      _rangeEnd = day;
      _rangeSelectionMode = RangeSelectionMode.toggledOn;
    });
    await _toggleDateAvailability(_rangeStart!, day);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: colorScheme.surface,
        body: Center(
          child: CircularProgressIndicator(color: colorScheme.primary),
        ),
      );
    }

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
              child: Row(
                children: [
                  if (widget.showBackButton)
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                    ),
                  Text(
                    'Hall Availability',
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    iconSize: 22,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 40,
                      minHeight: 40,
                    ),
                    tooltip: 'Refresh',
                    onPressed: () async {
                      await _loadHallListings();
                      await _loadUnavailableDates();
                    },
                    icon: Icon(
                      Icons.refresh,
                      color: colorScheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
            if (_hallListings.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey(_selectedHallId),
                  initialValue: _selectedHallId,
                  decoration: InputDecoration(
                    labelText: 'Listing',
                    isDense: true,
                    filled: true,
                    fillColor: colorScheme.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colorScheme.outlineVariant),
                    ),
                  ),
                  items: _hallListings
                      .map(
                        (hall) => DropdownMenuItem<String>(
                          value: hall.id,
                          child: Text(hall.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) async {
                    if (value == null) return;
                    setState(() {
                      _selectedHallId = value;
                      _bookedDates = {};
                      _unavailableDates = {};
                      _rangeStart = null;
                      _rangeEnd = null;
                      _rangeSelectionMode = RangeSelectionMode.toggledOff;
                    });
                    await _loadUnavailableDates();
                  },
                ),
              ),
            Expanded(
              child: _hallListings.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(16),
                            border:
                                Border.all(color: colorScheme.outlineVariant),
                          ),
                          child: Text(
                            'When you publish a listing, you will see a calendar here.\n\nEach listing gets its own calendar to manage unavailable dates.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                              fontSize: 15,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerLowest,
                              borderRadius: BorderRadius.circular(20),
                              border:
                                  Border.all(color: colorScheme.outlineVariant),
                            ),
                            padding: const EdgeInsets.all(16),
                            child: TableCalendar(
                              firstDay: DateTime.now(),
                              lastDay:
                                  DateTime.now().add(const Duration(days: 365)),
                              focusedDay: _focusedDay,
                              rangeStartDay: _rangeStart,
                              rangeEndDay: _rangeEnd,
                              rangeSelectionMode: _rangeSelectionMode,
                              selectedDayPredicate: (day) {
                                final normalized = _dateOnly(day);
                                if (_rangeStart != null && _rangeEnd != null) {
                                  return !normalized.isBefore(_rangeStart!) &&
                                      !normalized.isAfter(_rangeEnd!);
                                }
                                return isSameDay(_selectedDay, normalized);
                              },
                              onDaySelected: _handleDayTap,
                              onPageChanged: (focusedDay) {
                                _focusedDay = focusedDay;
                              },
                              calendarStyle: CalendarStyle(
                                defaultTextStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: 14,
                                ),
                                weekendTextStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: 14,
                                ),
                                selectedDecoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                selectedTextStyle: TextStyle(
                                  color: colorScheme.onPrimary,
                                ),
                                rangeHighlightColor:
                                    colorScheme.primary.withValues(alpha: 0.18),
                                rangeStartDecoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                rangeEndDecoration: BoxDecoration(
                                  color: colorScheme.primary,
                                  shape: BoxShape.circle,
                                ),
                                withinRangeTextStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                ),
                                todayDecoration: BoxDecoration(
                                  color: colorScheme.primaryContainer
                                      .withValues(alpha: 0.5),
                                  shape: BoxShape.circle,
                                ),
                                outsideTextStyle: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                disabledTextStyle: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                cellMargin: const EdgeInsets.all(4),
                                cellPadding: const EdgeInsets.all(0),
                              ),
                              headerStyle: HeaderStyle(
                                formatButtonVisible: false,
                                titleTextStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                                leftChevronIcon: Icon(Icons.chevron_left,
                                    color: colorScheme.primary, size: 24),
                                rightChevronIcon: Icon(Icons.chevron_right,
                                    color: colorScheme.primary, size: 24),
                                titleCentered: true,
                              ),
                              daysOfWeekStyle: DaysOfWeekStyle(
                                weekdayStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                                weekendStyle: TextStyle(
                                  color: colorScheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              availableGestures: AvailableGestures.all,
                              calendarFormat: CalendarFormat.month,
                              pageAnimationEnabled: true,
                              calendarBuilders: CalendarBuilders(
                                defaultBuilder: (context, day, focusedDay) {
                                  final normalized = _dateOnly(day);
                                  // Grey out both booked dates and unavailable dates
                                  if (_bookedDates.contains(normalized) ||
                                      _unavailableDates.contains(normalized)) {
                                    return Center(
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: colorScheme
                                              .surfaceContainerHighest
                                              .withValues(alpha: 0.4),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: Text(
                                            '${day.day}',
                                            style: TextStyle(
                                              color: colorScheme
                                                  .onSurfaceVariant
                                                  .withValues(alpha: 0.5),
                                              fontSize: 14,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  return null;
                                },
                              ),
                            ),
                          ),
                          ...() {
                            final today = _dateOnly(DateTime.now());
                            final futureUnavailableDates = _unavailableDates
                                .where((date) => !date.isBefore(today))
                                .toList()
                                .sorted((a, b) => a.compareTo(b));
                            final futureBookedDates = _bookedDates
                                .where((date) => !date.isBefore(today))
                                .toList()
                                .sorted((a, b) => a.compareTo(b));

                            return [
                              const SizedBox(height: 24),
                              // Booked dates section
                              Text(
                                'Booked by Guests',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (futureBookedDates.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: colorScheme.outlineVariant),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'No upcoming dates booked by guests',
                                      style: TextStyle(
                                        color: colorScheme.onSurfaceVariant,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: futureBookedDates
                                      .map((date) => Material(
                                            color: colorScheme.error
                                                .withValues(alpha: 0.7),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 8),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.lock,
                                                      size: 16,
                                                      color:
                                                          colorScheme.onError),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    '${date.month}/${date.day}/${date.year}',
                                                    style: TextStyle(
                                                      color:
                                                          colorScheme.onError,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                              const SizedBox(height: 24),
                              Text(
                                'Marked as Unavailable',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 12),
                              if (futureUnavailableDates.isEmpty)
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: colorScheme.outlineVariant),
                                  ),
                                  child: Center(
                                    child: Text(
                                      'No upcoming dates marked as unavailable',
                                      style: TextStyle(
                                        color: colorScheme.onSurfaceVariant,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: futureUnavailableDates
                                      .map((date) => Material(
                                            color: colorScheme.errorContainer
                                                .withValues(alpha: 0.7),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            child: InkWell(
                                              onTap: () =>
                                                  _toggleDateAvailability(
                                                      date, date),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 12,
                                                        vertical: 8),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(Icons.close,
                                                        size: 16,
                                                        color: colorScheme
                                                            .onErrorContainer),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      '${date.month}/${date.day}/${date.year}',
                                                      style: TextStyle(
                                                        color: colorScheme
                                                            .onErrorContainer,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                ),
                              const SizedBox(height: 32),
                            ];
                          }(),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HostHallListing {
  final String id;
  final String name;

  const _HostHallListing({required this.id, required this.name});
}

extension on List<DateTime> {
  List<DateTime> sorted(int Function(DateTime a, DateTime b) compare) {
    final List<DateTime> result = [...this];
    result.sort(compare);
    return result;
  }
}
