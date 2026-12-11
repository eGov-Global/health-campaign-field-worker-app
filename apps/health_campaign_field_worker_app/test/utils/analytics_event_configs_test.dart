import 'package:digit_flow_builder/action_handler/executors/analytics_event_executor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/registration_bednet_flows.dart';

/// Every LOG_ANALYTICS_EVENT action anywhere in [node].
List<Map> analyticsActions(Object? node) {
  if (node is List) return node.expand(analyticsActions).toList();
  if (node is! Map) return const [];
  return [
    if (node['actionType'] == AnalyticsEventExecutor.actionType) node,
    ...node.values.expand(analyticsActions),
  ];
}

void main() {
  test('bednet analytics events follow the LOG_ANALYTICS_EVENT rules', () {
    final actions = analyticsActions(sampleBednetFlows);

    final names = actions
        .map((action) => (action['properties'] as Map)['name'] as String)
        .toSet();
    expect(names, {
      'bednet_delivery_submitted',
      'member_add_submitted',
      'member_edit_submitted',
    });

    for (final action in actions) {
      final properties = action['properties'] as Map;
      final name = properties['name'];
      expect(AnalyticsEventExecutor.eventNameError(name), isNull,
          reason: '$name');

      final params = properties['params'] as List? ?? const [];
      expect(params.length,
          lessThanOrEqualTo(AnalyticsEventExecutor.maxConfigParams));
      for (final param in params.cast<Map>()) {
        final key = param['key'];
        expect(AnalyticsEventExecutor.paramKeyError(key), isNull,
            reason: '$name.$key');
        expect(
          AnalyticsEventExecutor.looksPersonal(key as String, param['value']),
          isFalse,
          reason: '$name.$key',
        );
      }
    }
  });
}
