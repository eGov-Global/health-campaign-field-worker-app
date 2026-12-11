import 'package:digit_flow_builder/blocs/flow_crud_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FlowCrudBloc.completionEventName', () {
    test('converts a model type name to a snake_case completion event', () {
      expect(
        FlowCrudBloc.completionEventName('StockReconciliationModel'),
        'stock_reconciliation_complete',
      );
      expect(FlowCrudBloc.completionEventName('TaskModel'), 'task_complete');
      expect(
        FlowCrudBloc.completionEventName('PgrServiceModel'),
        'pgr_service_complete',
      );
    });

    test('only strips a trailing Model suffix', () {
      expect(
        FlowCrudBloc.completionEventName('ModelAudit'),
        'model_audit_complete',
      );
    });
  });

  group('FlowCrudBloc.completionAnalyticsEvents', () {
    test('groups registration entities into one registration_complete', () {
      final events = FlowCrudBloc.completionAnalyticsEvents([
        'IndividualModel',
        'HouseholdModel',
        'HouseholdMemberModel',
        'IndividualModel',
      ]);

      expect(events, {
        'registration_complete': {
          'entity_types': [
            'HouseholdMemberModel',
            'HouseholdModel',
            'IndividualModel',
          ],
        },
      });
    });

    test('logs one completion event per other entity type', () {
      final events = FlowCrudBloc.completionAnalyticsEvents([
        'HouseholdModel',
        'ProjectBeneficiaryModel',
        'TaskModel',
        'TaskModel',
      ]);

      expect(events.keys, [
        'registration_complete',
        'project_beneficiary_complete',
        'task_complete',
      ]);
      expect(events['task_complete'], isEmpty);
    });

    test('returns no events for an empty create', () {
      expect(FlowCrudBloc.completionAnalyticsEvents(const []), isEmpty);
    });
  });
}
