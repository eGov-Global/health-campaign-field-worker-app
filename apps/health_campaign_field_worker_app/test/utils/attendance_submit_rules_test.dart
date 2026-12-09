import 'package:digit_data_model/models/entities/attendance_log.dart';
import 'package:digit_data_model/models/entities/attendance_register.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/utils/attendance_utils.dart';

void main() {
  group('readyToSubmit', () {
    bool ready({
      Set<String?> listed = const {'a', 'b'},
      Set<String?> submitted = const {},
      Set<String?> drafted = const {},
      Set<String?> marked = const {},
    }) =>
        AttendanceUtils.readyToSubmit(
          listed: listed,
          submitted: submitted,
          drafted: drafted,
          marked: marked,
        );

    test('needs every attendee drafted or marked', () {
      expect(ready(marked: {'a'}), isFalse);
      expect(ready(marked: {'a', 'b'}), isTrue);
      expect(ready(drafted: {'a'}, marked: {'b'}), isTrue);
    });

    test('attendees already submitted count as done', () {
      expect(ready(submitted: {'a'}, marked: {'b'}), isTrue);
      expect(ready(submitted: {'a'}, drafted: {'b'}), isTrue);
      expect(ready(submitted: {'a'}), isFalse);
    });

    test('a fully submitted session cannot be submitted again', () {
      expect(ready(submitted: {'a', 'b'}), isFalse);
      expect(ready(submitted: {'a', 'b'}, marked: {'a'}), isFalse);
    });

    test('nothing listed means nothing to submit', () {
      expect(ready(listed: const {}, marked: {'a'}), isFalse);
    });
  });

  group('submittedIds', () {
    final entry = DateTime(2026, 12, 9, 9).millisecondsSinceEpoch;
    final exit = DateTime(2026, 12, 9, 18).millisecondsSinceEpoch;

    AttendanceLogModel log(String id, int time, bool uploaded) =>
        AttendanceLogModel(
            individualId: id, time: time, uploadToServer: uploaded);

    test('only uploaded logs at the session times', () {
      final other = DateTime(2026, 12, 8, 9).millisecondsSinceEpoch;
      final ids = AttendanceUtils.submittedIds(
        [
          log('a', entry, true),
          log('b', exit, false),
          log('c', other, true),
        ],
        entry,
        exit,
      );
      expect(ids, {'a'});
    });

    test('sessionSubmittedIds reads the register for the picked date', () {
      // Single-session register: entry 09:00, exit 18:00 of the day.
      final register = AttendanceRegisterModel(
        id: 'reg-1',
        attendanceLog: [log('a', entry, true), log('b', entry, false)],
      );
      final date = DateTime(2026, 12, 9).millisecondsSinceEpoch;

      expect(AttendanceUtils.sessionSubmittedIds(register, date, true), {'a'});
      expect(
        AttendanceUtils.sessionSubmittedIds(register, '$date', 'true'),
        {'a'},
      );
      expect(
          AttendanceUtils.sessionSubmittedIds(register, null, true), isEmpty);
    });
  });

  test('parseIsMorning accepts bool, string and null', () {
    expect(AttendanceUtils.parseIsMorning(true), isTrue);
    expect(AttendanceUtils.parseIsMorning(false), isFalse);
    expect(AttendanceUtils.parseIsMorning('true'), isTrue);
    expect(AttendanceUtils.parseIsMorning('false'), isFalse);
    expect(AttendanceUtils.parseIsMorning(null), isTrue);
  });
}
