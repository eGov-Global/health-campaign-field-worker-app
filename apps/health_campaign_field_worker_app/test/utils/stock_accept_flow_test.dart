import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/manage_stock.dart';

void main() {
  // The receiver's RECEIVED row carries their own project and user, which is
  // what stock reconciliation and the received report filter on. Without the
  // CREATE_EVENT step accepted stock is missing from both.
  test('Accept creates the RECEIVED row before updating the dispatch', () {
    final flow = (sampleInventoryFlows['flows'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((f) => f['name'] == 'stockReceiptDetails');
    final page = (flow['pages'] as List).first as Map;

    for (final actions in [flow['onAction'], page['onAction']]) {
      expect(
        (actions as List).map((a) => (a as Map)['actionType']),
        [
          'FETCH_TRANSFORMER_CONFIG',
          'CREATE_EVENT',
          'UPDATE_EVENT',
          'UPDATE_STOCK_BALANCE',
          'NAVIGATION',
        ],
      );
    }
  });
}
