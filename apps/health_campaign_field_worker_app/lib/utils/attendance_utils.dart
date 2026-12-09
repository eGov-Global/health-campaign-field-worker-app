import 'package:digit_data_model/models/entities/attendance_log.dart';
import 'package:digit_data_model/models/entities/attendance_register.dart';
import 'package:digit_data_model/models/entities/attendee.dart';

import 'date_util_attendance.dart';

class AttendanceUtils {
  /// Whether [attendee] can be listed and marked on [selectedDate] (epoch ms,
  /// today when null): enrolled on or before that day and not de-enrolled yet.
  ///
  /// Enrolment is compared by calendar day, so someone enrolled at noon is
  /// listed for that whole day. A missing date never hides the attendee.
  ///
  /// Accepts an [AttendeeModel] or the wrapper's `{entity: AttendeeModel, ...}`
  /// Map, where the dates live on `entity` unless spread onto the top level.
  static bool isAttendeeEnrolled(dynamic attendee, [int? selectedDate]) {
    final fields = attendee is Map ? attendee : const {};
    final entity = attendee is Map ? attendee['entity'] : attendee;
    final model = entity is AttendeeModel ? entity : null;

    final enrollmentDate =
        _toEpoch(fields['enrollmentDate'] ?? model?.enrollmentDate);
    final denrollmentDate =
        _toEpoch(fields['denrollmentDate'] ?? model?.denrollmentDate);

    final now = DateTime.now();
    final day = selectedDate != null
        ? DateTime.fromMillisecondsSinceEpoch(selectedDate)
        : now;
    final nextDay =
        DateTime(day.year, day.month, day.day + 1).millisecondsSinceEpoch;

    if (enrollmentDate != null && enrollmentDate >= nextDay) return false;

    return denrollmentDate == null ||
        denrollmentDate >= now.millisecondsSinceEpoch;
  }

  /// Whether the attendance QR scanner should show for [selectedDate] (epoch
  /// ms): only on today's date, and only while someone in [attendees] who is
  /// listed for that day has no submitted (uploaded) log at the session's
  /// [entryTime] / [exitTime].
  ///
  /// Today's Present/Absent buttons only appear after a scan, so hiding the
  /// scanner as soon as anyone was submitted would leave attendees added
  /// after a submit with no way to be marked.
  static bool hasAttendeesToScan({
    required int selectedDate,
    required List<AttendeeModel> attendees,
    required List<AttendanceLogModel> logs,
    required int? entryTime,
    required int? exitTime,
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final day = DateTime.fromMillisecondsSinceEpoch(selectedDate);
    final isToday = day.year == today.year &&
        day.month == today.month &&
        day.day == today.day;
    if (!isToday) return false;

    final submitted = submittedIds(logs, entryTime, exitTime);

    final listed =
        attendees.where((a) => isAttendeeEnrolled(a, selectedDate)).toList();
    // No attendees to compare against: show unless the session has a submit.
    if (listed.isEmpty) return submitted.isEmpty;

    return listed.any((a) => !submitted.contains(a.individualId));
  }

  /// individualIds whose attendance for the session is submitted: they have
  /// an uploaded log at the session's [entryTime] / [exitTime].
  static Set<String?> submittedIds(
    Iterable<AttendanceLogModel> logs,
    int? entryTime,
    int? exitTime,
  ) =>
      logs
          .where((log) =>
              log.time != null &&
              (log.time == entryTime || log.time == exitTime) &&
              log.uploadToServer == true)
          .map((log) => log.individualId)
          .toSet();

  /// [submittedIds] for [register]'s session on [selectedDate] (epoch ms) and
  /// [sessionToggle] (see [parseIsMorning]). Empty when the date is missing.
  static Set<String?> sessionSubmittedIds(
    AttendanceRegisterModel register,
    dynamic selectedDate,
    dynamic sessionToggle,
  ) {
    final day = _toEpoch(selectedDate);
    if (day == null) return {};
    final times = attendanceTime(day, parseIsMorning(sessionToggle), register);
    return submittedIds(
      register.attendanceLog ?? const [],
      times?['entryTime'] as int?,
      times?['exitTime'] as int?,
    );
  }

  /// Whether a session can be submitted: some listed attendee is still to be
  /// submitted, and each of them is either saved as a draft or marked on
  /// screen. Attendees already submitted for the session count as done, so a
  /// session submitted before someone new was enrolled can be submitted
  /// again for the newcomer; a fully submitted session can't.
  static bool readyToSubmit({
    required Set<String?> listed,
    required Set<String?> submitted,
    required Set<String?> drafted,
    required Set<String?> marked,
  }) {
    final pending = listed.difference(submitted);
    return pending.isNotEmpty &&
        pending.every((id) => drafted.contains(id) || marked.contains(id));
  }

  /// Parses the `sessionToggle` widgetData value: the toggle stores a bool,
  /// the template resolver can surface it as "true" / "false", and it is
  /// null before the toggle is built (morning).
  static bool parseIsMorning(dynamic value) {
    if (value is bool) return value;
    if (value == null) return true;
    return value.toString().toLowerCase() == 'true';
  }

  static int? _toEpoch(dynamic value) =>
      value is int ? value : int.tryParse(value?.toString() ?? '');

  // Helper function matching hasLogWithType logic
  static bool hasLogWithType(attendanceLog, DateTime date, String type) {
    final logTime = type == 'ENTRY'
        ? DateTime(date.year, date.month, date.day, 9).millisecondsSinceEpoch
        : DateTime(date.year, date.month, date.day, 18).millisecondsSinceEpoch;

    if (attendanceLog == null) return false;

    return attendanceLog.any((element) {
      final elementTime = element.time;
      final elementType = element.type?.toString();
      return elementTime == logTime && elementType == type;
    });
  }

  static bool hasLogActiveStatus(attendanceLog, DateTime date, String type) {
    final logTime = type == 'ENTRY'
        ? DateTime(date.year, date.month, date.day, 9).millisecondsSinceEpoch
        : DateTime(date.year, date.month, date.day, 18).millisecondsSinceEpoch;

    if (attendanceLog == null) return false;

    return attendanceLog.any((element) {
      final elementTime = element.time;
      final elementType = element.type?.toString();
      final elementStatus = element.status;
      if (elementStatus == null) return false;
      if (elementTime == logTime && elementType == type) {
        return elementStatus == 'ACTIVE';
      }
      return false;
    });
  }

  static Map<String, dynamic>? attendanceTime(
      selectedDate, isMorning, attendanceRegisterModel) {
    final isNotSingleSession =
        attendanceRegisterModel?.additionalDetails?["sessions"] == 2;

    DateTime? dateSession = selectedDate != null
        ? DateTime.fromMillisecondsSinceEpoch(selectedDate)
        : null;

    if (dateSession == null) return null;

    var entryTime = isNotSingleSession
        ? AttendanceDateTimeManagement.getMillisecondEpoch(
            dateSession,
            isMorning ? 0 : 1,
            "entryTime",
          )
        : (DateTime(dateSession.year, dateSession.month, dateSession.day, 9)
            .millisecondsSinceEpoch);

    var exitTime = isNotSingleSession
        ? AttendanceDateTimeManagement.getMillisecondEpoch(
            dateSession,
            isMorning ? 0 : 1,
            "exitTime",
          )
        : (DateTime(dateSession.year, dateSession.month, dateSession.day, 18)
            .millisecondsSinceEpoch);

    return {
      "date": dateSession.toIso8601String(),
      "entryTime": entryTime,
      "exitTime": exitTime,
    };
  }

  static double attendanceStatus(
      String? individualId, DateTime selectedDate, Map? attendanceCollection) {
    // Check in-memory collection first — gives instant UI feedback after mark click
    if (attendanceCollection != null && individualId != null) {
      final entry = attendanceCollection[individualId];
      if (entry is Map) {
        return (entry['status'] as num?)?.toDouble() ?? -1.0;
      }
    }
    return -1.0;
  }

  static double attendanceLogsStatus(String? individualId,
      DateTime selectedDate, List<dynamic>? attendanceLogs) {
    if (attendanceLogs == null || individualId == null) return -1.0;

    // Fall back to stored attendanceLog from DB
    final filteredAttendanceLogs = attendanceLogs
        .where((attendanceLog) =>
            attendanceLog.individualId?.toString() == individualId)
        .toList();

    if (filteredAttendanceLogs.isEmpty) return -1.0;

    // Process attendanceLog if it exists and is a List

    final hasMorningLog = AttendanceUtils.hasLogWithType(
        filteredAttendanceLogs, selectedDate, 'ENTRY');
    final hasEveningLog = AttendanceUtils.hasLogWithType(
        filteredAttendanceLogs, selectedDate, 'EXIT');
    if (hasMorningLog && hasEveningLog) {
      final morningLogActive = AttendanceUtils.hasLogActiveStatus(
          filteredAttendanceLogs, selectedDate, 'ENTRY');
      final eveningActive = AttendanceUtils.hasLogActiveStatus(
          filteredAttendanceLogs, selectedDate, 'EXIT');

      if (morningLogActive && eveningActive) {
        return 1.0; // present
      } else if (!morningLogActive && !eveningActive) {
        return 0.0; // absent
      } else {
        return 0.5; // half day
      }
    }
    return -1.0;
  }

  static List<Map<DateTime, bool>> generateAttendanceLogDateList(
    int startMillis,
    int endMillis,
    List<AttendanceLogModel> completedLogs,
  ) {
    List<Map<DateTime, bool>> dateList = [];

    // Convert milliseconds to DateTime objects
    DateTime startDate = DateTime.fromMillisecondsSinceEpoch(startMillis);
    DateTime endDate = DateTime.fromMillisecondsSinceEpoch(endMillis);

    // Calculate the number of days between start and end dates
    final daysDifference = endDate.difference(startDate).inDays;

    // Generate date list directly based on the number of days
    for (int i = 0; i <= daysDifference; i++) {
      DateTime currentDate = startDate.add(Duration(days: i));
      bool hasMorningLog =
          AttendanceUtils.hasLogWithType(completedLogs, currentDate, "ENTRY");
      bool hasEveningLog =
          AttendanceUtils.hasLogWithType(completedLogs, currentDate, "EXIT");
      dateList.add({
        currentDate: hasMorningLog && hasEveningLog,
      });
    }

    return dateList;
  }
}
