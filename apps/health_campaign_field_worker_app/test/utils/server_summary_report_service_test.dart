import 'package:digit_data_model/models/entities/project_type.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/data/local_store/server_summary_report_storage.dart';
import 'package:health_campaign_field_worker_app/data/repositories/summary_report_remote_repository.dart';
import 'package:health_campaign_field_worker_app/data/services/server_summary_report_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const userUuid = 'user-1';
  const projectId = 'project-1';
  final cycle = ProjectCycle(id: 1, startDate: 0, endDate: 1 << 52);

  ServerSummaryReport report(String date, Map<String, double> consumed) =>
      ServerSummaryReport(
        date: date,
        createdBy: userUuid,
        householdsRegistered: 0,
        individualRegistered: 0,
        beneficiariesRegistered: 0,
        childrenTreated: 0,
        stockConsumedMap: consumed,
      );

  late ServerSummaryReportService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    service = ServerSummaryReportService(
      storage: ServerSummaryReportStorage.instance,
    );
    await service.clearSummaryReportData();
    await service.initializeForContext(
      userUuid: userUuid,
      projectId: projectId,
      currentCycle: cycle,
    );
  });

  test('leaves balances unchanged when there is no server report', () async {
    final balances = {'pv-1': 40.0};

    expect(await service.deductServerConsumption(balances), balances);
  });

  test('takes server consumption summed over all days off each product',
      () async {
    await service.syncSummaryReports(
      userUuid: userUuid,
      projectId: projectId,
      currentCycle: cycle,
      reports: [
        report('2026-12-01', {'pv-1': 10, 'pv-2': 3}),
        report('2026-12-02', {'pv-1': 5}),
      ],
    );

    final result = await service.deductServerConsumption({
      'pv-1': 40,
      'pv-2': 3,
      'pv-3': 7,
    });

    expect(result, {'pv-1': 25.0, 'pv-2': 0.0, 'pv-3': 7.0});
  });

  test('never returns a negative balance', () async {
    await service.syncSummaryReports(
      userUuid: userUuid,
      projectId: projectId,
      currentCycle: cycle,
      reports: [
        report('2026-12-01', {'pv-1': 50}),
      ],
    );

    expect(
      await service.deductServerConsumption({'pv-1': 20}),
      {'pv-1': 0.0},
    );
  });

  test('ignores reports stored for another user', () async {
    await service.syncSummaryReports(
      userUuid: 'someone-else',
      projectId: projectId,
      currentCycle: cycle,
      reports: [
        report('2026-12-01', {'pv-1': 10}),
      ],
    );

    expect(
      await service.deductServerConsumption({'pv-1': 40}),
      {'pv-1': 40.0},
    );
  });
}
