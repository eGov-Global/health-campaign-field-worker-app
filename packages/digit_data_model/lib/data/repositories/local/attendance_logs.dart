import 'dart:async';
import 'dart:convert';

import 'package:collection/collection.dart';
import 'package:digit_data_model/data_model.dart';
import 'package:drift/drift.dart';

import '../../../models/entities/attendance_log.dart';

class AttendanceLogsLocalRepository
    extends LocalRepository<AttendanceLogModel, AttendanceLogSearchModel> {
  AttendanceLogsLocalRepository(super.sql, super.opLogManager);

  @override
  FutureOr<List<AttendanceLogModel>> search(
    AttendanceLogSearchModel query, [
    String? userId,
  ]) async {
    return retryLocalCallOperation<List<AttendanceLogModel>>(() async {
      final selectQuery = sql.select(sql.attendance).join([]);

      final results = await (selectQuery
            ..where(buildAnd([
              if (query.individualId != null)
                sql.attendance.individualId.equals(
                  query.individualId!,
                ),
              if (query.registerId != null)
                sql.attendance.registerId.equals(
                  query.registerId!,
                ),
              if (query.uploadToServer != null)
                sql.attendance.uploadToServer.equals(
                  query.uploadToServer!,
                ),
            ])))
          .get();

      return results
          .map((e) {
            final attendeeLog = e.readTableOrNull(sql.attendance);
            if (attendeeLog == null) return null;

            return AttendanceLogModel(
              id: attendeeLog.id,
              registerId: attendeeLog.registerId,
              individualId: attendeeLog.individualId,
              status: attendeeLog.status,
              clientReferenceId: attendeeLog.clientReferenceId,
              time: attendeeLog.time,
              type: attendeeLog.type,
              uploadToServer: attendeeLog.uploadToServer,
              additionalDetails: attendeeLog.additionalFields != null
                  ? jsonDecode(attendeeLog.additionalFields!.toString())
                  : null,
              auditDetails: AuditDetails(
                createdTime: attendeeLog.auditCreatedTime!,
                createdBy: attendeeLog.auditCreatedBy!,
                lastModifiedBy: attendeeLog.auditModifiedBy,
                lastModifiedTime: attendeeLog.auditModifiedTime,
              ),
              clientAuditDetails: ClientAuditDetails(
                createdTime: attendeeLog.clientCreatedTime!,
                createdBy: attendeeLog.clientCreatedBy!,
                lastModifiedBy: attendeeLog.clientModifiedBy,
                lastModifiedTime: attendeeLog.clientModifiedTime,
              ),
            );
          })
          .whereNotNull()
          .where((element) => element.isDeleted != true)
          .toList();
    });
  }

  @override
  FutureOr<void> create(
    AttendanceLogModel entity, {
    bool createOpLog = true,
    DataOperation dataOperation = DataOperation.create,
  }) async {
    return retryLocalCallOperation(() async {
      final logCompanion = entity.companion;

      await sql.batch((batch) async {
        batch.insert(
          sql.attendance,
          logCompanion,
          mode: InsertMode.insertOrReplace,
        );
      });

      // Draft logs ("save and mark later", uploadToServer == false) stay
      // local-only, like the original attendance package's save-as-draft.
      // Re-saving a draft reuses its clientReferenceId, so queuing an oplog on
      // every save left several create entries for one record: only the
      // oldest (stale) one synced and the rest could never sync. The log is
      // queued once, when it is submitted with uploadToServer == true.
      await super.create(
        entity,
        createOpLog: createOpLog && entity.uploadToServer == true,
      );
    });
  }

  /// Writes [entity] over the stored log with the same clientReferenceId.
  ///
  /// Sync down calls this with the server's copy of each synced log, which
  /// is how the server-generated `id` and `rowVersion` reach the local table.
  /// Without this override only the base class ran, which writes nothing to
  /// SQL, so `id` stayed null after the search call.
  @override
  FutureOr<void> update(
    AttendanceLogModel entity, {
    bool createOpLog = true,
    DataOperation dataOperation = DataOperation.update,
  }) async {
    return retryLocalCallOperation(() async {
      final clientReferenceId = entity.clientReferenceId;

      // uploadToServer is local-only: the server's copy doesn't carry it and
      // decodes as false, so never let an update turn a submitted log back
      // into a draft. Likewise keep the stored additional details when the
      // incoming copy has none.
      final companion = entity.companion.copyWith(
        uploadToServer:
            entity.uploadToServer == true ? null : const Value.absent(),
        additionalFields:
            entity.additionalDetails == null ? const Value.absent() : null,
      );

      final updatedRows = clientReferenceId == null
          ? 0
          : await (sql.update(sql.attendance)
                ..where((t) => t.clientReferenceId.equals(clientReferenceId)))
              .write(companion);

      if (updatedRows == 0) {
        await sql.into(sql.attendance).insert(
              entity.companion,
              mode: InsertMode.insertOrReplace,
            );
      }

      await super.update(
        entity,
        createOpLog: createOpLog,
        dataOperation: dataOperation,
      );
    });
  }

  @override
  FutureOr<void> bulkCreate(
    List<AttendanceLogModel> entities,
  ) async {
    return retryLocalCallOperation(() async {
      final logsCompanions = entities
          .map((e) => e.companion.copyWith(
                uploadToServer: const Value(true),
              ))
          .toList();

      await sql.batch((batch) async {
        batch.insertAll(
          sql.attendance,
          logsCompanions,
          mode: InsertMode.insertOrReplace,
        );
      });
    });
  }

  @override
  DataModelType get type => DataModelType.attendance;
}
