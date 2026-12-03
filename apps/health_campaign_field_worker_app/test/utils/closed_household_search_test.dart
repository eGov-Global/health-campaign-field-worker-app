import 'package:digit_crud_bloc/models/global_search_params.dart';
import 'package:digit_flow_builder/flow_builder.dart';
import 'package:digit_flow_builder/utils/base_search_filters.dart';
import 'package:digit_flow_builder/utils/function_registry.dart';
import 'package:digit_flow_builder/widgets/flow_widget_interface.dart';
import 'package:digit_ui_components/digit_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/registration_bednet_flows.dart';

/// Beneficiary search hides closed households, and the closed household
/// filter option, from users without the REGISTRAR role.
void main() {
  final search = Map<String, dynamic>.from(
      ((sampleBednetFlows as Map)['flows'] as List)
          .cast<Map>()
          .firstWhere((f) => f['name'] == 'searchBeneficiary'));

  Map<String, dynamic>? findField(dynamic node, String fieldName) {
    if (node is Map) {
      if (node['fieldName'] == fieldName) return node.cast<String, dynamic>();
      for (final value in node.values) {
        final found = findField(value, fieldName);
        if (found != null) return found;
      }
    } else if (node is List) {
      for (final item in node) {
        final found = findField(item, fieldName);
        if (found != null) return found;
      }
    }
    return null;
  }

  setUpAll(initializeFunctionRegistry);

  void signInAs(List<String> roles) => FlowBuilderSingleton()
      .setUserRoles(roles.map((code) => {'code': code}).toList());

  const nameSearch = [
    {
      'key': 'givenName',
      'value': 'jo',
      'operation': 'containsAll',
      'root': 'name',
    }
  ];

  group('search filters', () {
    test('exclude closed households for a distributor', () {
      signInAs(['DISTRIBUTOR']);

      expect(baseSearchFilters(search, nameSearch), [
        const SearchFilter(
          root: 'task',
          field: 'status',
          operator: 'notExists',
          value: {
            'values': ['CLOSED_HOUSEHOLD'],
          },
        ),
      ]);
    });

    test('leave closed households in for a registrar', () {
      signInAs(['REGISTRAR']);
      expect(baseSearchFilters(search, nameSearch), isEmpty);

      signInAs(['REGISTRAR', 'DISTRIBUTOR']);
      expect(baseSearchFilters(search, nameSearch), isEmpty);
    });

    test('still apply next to a status filter from the filter popup', () {
      signInAs(['DISTRIBUTOR']);

      expect(
        baseSearchFilters(search, [
          ...nameSearch,
          {
            'key': 'status',
            'value': ['ADMINISTRATION_SUCCESS'],
            'operation': 'in',
            'root': 'task',
          },
        ]),
        hasLength(1),
      );
    });

    test('give way to the not administered filter, which already drops them',
        () {
      signInAs(['DISTRIBUTOR']);

      // Households with no task at all; a closed household has one.
      expect(
        baseSearchFilters(search, [
          {
            'key': 'status',
            'value': {'values': []},
            'operation': 'notExists',
            'root': 'task',
          },
        ]),
        isEmpty,
      );
    });
  });

  group('status filter options', () {
    // MDMS fills `enums` from HCM.SEARCH_HOUSEHOLD_FILTERS.
    final statusFilter = {
      ...findField(search, 'selectedStatus')!,
      'enums': [
        {'code': 'ADMINISTRATION_SUCCESS', 'name': 'ADMINISTRATION_SUCCESS'},
        {'code': 'CLOSED_HOUSEHOLD', 'name': 'CLOSED_HOUSEHOLD'},
      ],
    };

    Future<void> showStatusFilter(WidgetTester tester) async {
      WidgetRegistry.initialize();
      await tester.pumpWidget(MaterialApp(
        theme: DigitTheme.instance.mobileTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) =>
                FlowWidgetFactory.build(statusFilter, context, (_) {}),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('ADMINISTRATION_SUCCESS'), findsOneWidget);
    }

    testWidgets('hide closed household from a distributor', (tester) async {
      signInAs(['DISTRIBUTOR']);
      await showStatusFilter(tester);
      expect(find.text('CLOSED_HOUSEHOLD'), findsNothing);
    });

    testWidgets('show closed household to a registrar', (tester) async {
      signInAs(['REGISTRAR']);
      await showStatusFilter(tester);
      expect(find.text('CLOSED_HOUSEHOLD'), findsOneWidget);
    });
  });
}
