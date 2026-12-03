import 'package:digit_data_model/models/entities/attendee.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/utils/attendance_utils.dart';

void main() {
  final now = DateTime.now();

  int day(int offset, [int hour = 0]) =>
      DateTime(now.year, now.month, now.day + offset, hour)
          .millisecondsSinceEpoch;

  bool enrolled(int? from, int? to, [int? selectedDate]) =>
      AttendanceUtils.isAttendeeEnrolled(
        AttendeeModel(enrollmentDate: from, denrollmentDate: to),
        selectedDate,
      );

  test('hides attendees enrolled after the selected date', () {
    expect(enrolled(day(-2), null, day(-3)), isFalse);
    expect(enrolled(day(-2), null, day(-1)), isTrue);
    expect(enrolled(day(1), null), isFalse);
  });

  test('enrolment counts for the whole calendar day', () {
    expect(enrolled(day(-2, 15), null, day(-2)), isTrue);
    expect(enrolled(day(-1), null, day(-2, 23)), isFalse);
  });

  test('de-enrolled attendees stay hidden on every date', () {
    expect(enrolled(day(-5), day(-1)), isFalse);
    expect(enrolled(day(-5), day(-1), day(-3)), isFalse);
    expect(enrolled(day(-5), day(2)), isTrue);
  });

  test('missing dates do not hide the attendee', () {
    expect(enrolled(null, null), isTrue);
    expect(enrolled(null, null, day(-3)), isTrue);
  });

  test('reads the dates from the wrapper map shape', () {
    final item = {
      'individualId': 'ind-1',
      'entity': AttendeeModel(enrollmentDate: day(-2)),
    };
    expect(AttendanceUtils.isAttendeeEnrolled(item, day(-3)), isFalse);
    expect(AttendanceUtils.isAttendeeEnrolled(item, day(-2)), isTrue);
  });
}
