import 'package:digit_data_model/models/entities/attendance_log.dart';
import 'package:digit_data_model/models/entities/attendee.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/utils/attendance_utils.dart';

void main() {
  final now = DateTime(2026, 12, 9, 14);
  final today = DateTime(2026, 12, 9).millisecondsSinceEpoch;
  final yesterday = DateTime(2026, 12, 8).millisecondsSinceEpoch;
  final entry = DateTime(2026, 12, 9, 9).millisecondsSinceEpoch;
  final exit = DateTime(2026, 12, 9, 13).millisecondsSinceEpoch;

  AttendeeModel attendee(String id) => AttendeeModel(individualId: id);

  AttendanceLogModel log(String id, int time, {required bool uploaded}) =>
      AttendanceLogModel(
          individualId: id, time: time, uploadToServer: uploaded);

  bool scannerShown({
    int? date,
    required List<AttendeeModel> attendees,
    List<AttendanceLogModel> logs = const [],
  }) =>
      AttendanceUtils.hasAttendeesToScan(
        selectedDate: date ?? today,
        attendees: attendees,
        logs: logs,
        entryTime: entry,
        exitTime: exit,
        now: now,
      );

  test('shows on today when nobody is submitted', () {
    expect(scannerShown(attendees: [attendee('a'), attendee('b')]), isTrue);
  });

  test('stays shown while one attendee is still to be submitted', () {
    expect(
      scannerShown(
        attendees: [attendee('a'), attendee('b')],
        logs: [log('a', entry, uploaded: true), log('a', exit, uploaded: true)],
      ),
      isTrue,
    );
  });

  test('hides once every listed attendee is submitted', () {
    expect(
      scannerShown(
        attendees: [attendee('a'), attendee('b')],
        logs: [log('a', entry, uploaded: true), log('b', exit, uploaded: true)],
      ),
      isFalse,
    );
  });

  test('draft logs do not count as submitted', () {
    expect(
      scannerShown(
        attendees: [attendee('a')],
        logs: [log('a', entry, uploaded: false)],
      ),
      isTrue,
    );
  });

  test('logs from another session do not count', () {
    final otherSession = DateTime(2026, 12, 9, 15).millisecondsSinceEpoch;
    expect(
      scannerShown(
        attendees: [attendee('a')],
        logs: [log('a', otherSession, uploaded: true)],
      ),
      isTrue,
    );
  });

  test('hidden on any other date', () {
    expect(scannerShown(date: yesterday, attendees: [attendee('a')]), isFalse);
  });

  test('attendees not enrolled on the date are ignored', () {
    final later = AttendeeModel(
      individualId: 'late',
      enrollmentDate: DateTime(2026, 12, 10).millisecondsSinceEpoch,
    );
    expect(
      scannerShown(
        attendees: [attendee('a'), later],
        logs: [log('a', entry, uploaded: true)],
      ),
      isFalse,
    );
  });
}
