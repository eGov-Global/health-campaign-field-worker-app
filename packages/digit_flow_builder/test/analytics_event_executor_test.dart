import 'package:digit_flow_builder/action_handler/action_config.dart';
import 'package:digit_flow_builder/action_handler/action_executor_registry.dart';
import 'package:digit_flow_builder/action_handler/executors/analytics_event_executor.dart';
import 'package:digit_flow_builder/blocs/flow_crud_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef Executor = AnalyticsEventExecutor;

void main() {
  group('eventNameError', () {
    test('accepts lowercase snake_case names', () {
      expect(Executor.eventNameError('bednet_delivery_submitted'), isNull);
      expect(Executor.eventNameError('a${'b' * 39}'), isNull);
    });

    test('refuses missing or badly formed names', () {
      for (final name in [
        null,
        '',
        42,
        'Bednet_delivered',
        '1st_visit',
        '_private',
        'has-dash',
        'has space',
        'a${'b' * 40}',
      ]) {
        expect(Executor.eventNameError(name), isNotNull, reason: '$name');
      }
    });

    test('refuses reserved prefixes and names', () {
      for (final name in [
        'firebase_custom',
        'google_custom',
        'ga_custom',
        'session_start',
        'error',
        'login',
        'logout',
        'screen_view',
        'registration_complete',
        'task_complete',
      ]) {
        expect(Executor.eventNameError(name), isNotNull, reason: name);
      }
    });
  });

  group('paramKeyError', () {
    test('accepts snake_case keys', () {
      expect(Executor.paramKeyError('children_count'), isNull);
    });

    test('refuses keys the app adds and badly formed keys', () {
      for (final key in [
        'page_name',
        'occurred_at',
        'firebase_x',
        'Children',
        null,
      ]) {
        expect(Executor.paramKeyError(key), isNotNull, reason: '$key');
      }
    });
  });

  group('looksPersonal', () {
    test('flags personal words in the key', () {
      expect(Executor.looksPersonal('head_name', 'HOUSEHOLD'), isTrue);
      expect(Executor.looksPersonal('mobile_number', '123'), isTrue);
    });

    test('flags personal data in template paths', () {
      for (final template in [
        '{{item.name.givenName}}',
        '{{formData.individualDetails.dateOfBirth}}',
        '{{navigation.HouseholdClientReferenceId}}',
        '{{singleton.loggedInUserUuid}}',
        '{{item.IndividualModel.individualId}}',
        '{{formData.beneficiaryLocation.latitude}}',
        '{{fn:formatDate(individual.dateOfBirth)}}',
      ]) {
        expect(Executor.looksPersonal('value', template), isTrue,
            reason: template);
      }
    });

    test('allows counts, codes and literals', () {
      expect(
        Executor.looksPersonal(
            'member_count', '{{formData.householdDetails.memberCount}}'),
        isFalse,
      );
      expect(
        Executor.looksPersonal('status', '{{widgetData.selectedStatus}}'),
        isFalse,
      );
      expect(Executor.looksPersonal('flow', 'name'), isFalse);
    });
  });

  group('toParamValue', () {
    test('keeps numbers and trims text', () {
      expect(Executor.toParamValue(5), 5);
      expect(Executor.toParamValue(2.5), 2.5);
      expect(Executor.toParamValue('  BEDNET '), 'BEDNET');
    });

    test('converts booleans, dates and lists to text', () {
      expect(Executor.toParamValue(true), 'true');
      expect(
        Executor.toParamValue(DateTime.utc(2026, 1, 2)),
        '2026-01-02T00:00:00.000Z',
      );
      expect(Executor.toParamValue(['A', 2, false]), 'A,2,false');
    });

    test('truncates text to 100 characters', () {
      expect(Executor.toParamValue('x' * 150), 'x' * 100);
    });

    test('drops empty, unresolved and structured values', () {
      for (final value in [
        null,
        '',
        '   ',
        'null',
        '{{formData.x}}',
        double.nan,
        <String>[],
        [
          {'a': 1}
        ],
        {'a': 1},
        Object(),
      ]) {
        expect(Executor.toParamValue(value), isNull, reason: '$value');
      }
    });
  });

  group('buildParams', () {
    Object? resolve(Object? raw) => const {
          '{{formData.householdDetails.childrenCount}}': 3,
          '{{widgetData.selectedStatus}}': 'CLOSED_HOUSEHOLD',
        }[raw] ??
        (raw is String && raw.contains('{{') ? null : raw);

    test('resolves values and adds page_name', () {
      final warnings = <String>[];
      final params = Executor.buildParams(
        [
          {
            'key': 'children_count',
            'value': '{{formData.householdDetails.childrenCount}}'
          },
          {'key': 'status', 'value': '{{widgetData.selectedStatus}}'},
          {'key': 'flow', 'value': 'HOUSEHOLD'},
          {'key': 'missing', 'value': '{{navigation.notThere}}'},
        ],
        resolve,
        pageName: 'HOUSEHOLD',
        warn: warnings.add,
      );

      expect(params, {
        'children_count': 3,
        'status': 'CLOSED_HOUSEHOLD',
        'flow': 'HOUSEHOLD',
        'page_name': 'HOUSEHOLD',
      });
      expect(warnings, isEmpty);
    });

    test('skips invalid, duplicate and personal params with a warning', () {
      final warnings = <String>[];
      final params = Executor.buildParams(
        [
          'not a map',
          {'key': 'Bad Key', 'value': 'x'},
          {'key': 'page_name', 'value': 'x'},
          {'key': 'flow', 'value': 'A'},
          {'key': 'flow', 'value': 'B'},
          {'key': 'head', 'value': '{{item.name.givenName}}'},
        ],
        resolve,
        warn: warnings.add,
      );

      expect(params, {'flow': 'A'});
      expect(warnings, hasLength(5));
    });

    test('keeps at most 23 params from the config', () {
      final warnings = <String>[];
      final params = Executor.buildParams(
        [
          for (var i = 0; i < 30; i++) {'key': 'p$i', 'value': i},
        ],
        resolve,
        pageName: 'PAGE',
        warn: warnings.add,
      );

      expect(params, hasLength(Executor.maxConfigParams + 1));
      expect(params['page_name'], 'PAGE');
      expect(params.containsKey('p22'), isTrue);
      expect(params.containsKey('p23'), isFalse);
      expect(warnings, hasLength(7));
    });

    test('warns when params is not a list', () {
      final warnings = <String>[];
      expect(
        Executor.buildParams({'key': 'x'}, resolve, warn: warnings.add),
        isEmpty,
      );
      expect(warnings, hasLength(1));
      expect(Executor.buildParams(null, resolve), isEmpty);
    });
  });

  group('execute', () {
    late List<MapEntry<String, Map<String, dynamic>>> logged;

    setUp(() => logged = []);

    Future<void> capture(String name, Map<String, dynamic> params) async {
      logged.add(MapEntry(name, params));
    }

    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        }),
      ));
      return context;
    }

    ActionConfig action(Map<String, dynamic> properties) => ActionConfig(
          action: '',
          actionType: Executor.actionType,
          properties: properties,
        );

    testWidgets('logs the event with resolved params', (tester) async {
      final context = await pumpContext(tester);
      final contextData = <String, dynamic>{
        '_compositeKey': 'DELIVERY::DELIVERY_1',
        'formData': {
          'DeliveryDetails': {'deliveryComment': 'SUCCESSFUL'},
        },
        'navigation': {'isEdit': false},
      };

      final result = await Executor(logEvent: capture).execute(
        action({
          'name': 'bednet_delivery_submitted',
          'params': [
            {
              'key': 'delivery_comment',
              'value': '{{formData.DeliveryDetails.deliveryComment}}'
            },
            {'key': 'is_edit', 'value': '{{navigation.isEdit}}'},
            {'key': 'flow', 'value': 'DELIVERY'},
            {'key': 'head', 'value': '{{formData.individual.name}}'},
          ],
        }),
        context,
        contextData,
      );

      expect(result, same(contextData));
      expect(logged, hasLength(1));
      expect(logged.single.key, 'bednet_delivery_submitted');
      expect(logged.single.value, {
        'delivery_comment': 'SUCCESSFUL',
        'is_edit': 'false',
        'flow': 'DELIVERY',
        'page_name': 'DELIVERY',
      });
    });

    testWidgets('reads widgetData and item from the page state',
        (tester) async {
      final context = await pumpContext(tester);
      const compositeKey = 'searchBeneficiary::searchBeneficiary_test';
      FlowCrudStateRegistry().updateByCompositeKey(
        compositeKey,
        const FlowCrudState(
          widgetData: {'selectedStatus': 'CLOSED_HOUSEHOLD'},
          stateWrapper: [
            {'memberCount': 4},
          ],
        ),
      );
      addTearDown(
          () => FlowCrudStateRegistry().disposeByCompositeKey(compositeKey));

      await Executor(logEvent: capture).execute(
        action({
          'name': 'beneficiary_search_filtered',
          'params': [
            {'key': 'status', 'value': '{{widgetData.selectedStatus}}'},
            {'key': 'member_count', 'value': '{{item.memberCount}}'},
          ],
        }),
        context,
        {'_compositeKey': compositeKey},
      );

      expect(logged.single.value, {
        'status': 'CLOSED_HOUSEHOLD',
        'member_count': 4,
        'page_name': 'searchBeneficiary',
      });
    });

    testWidgets('skips an invalid event name', (tester) async {
      final context = await pumpContext(tester);
      final contextData = <String, dynamic>{};

      final result = await Executor(logEvent: capture).execute(
        action({'name': 'login'}),
        context,
        contextData,
      );

      expect(result, same(contextData));
      expect(logged, isEmpty);
    });

    testWidgets('never fails the chain when logging fails', (tester) async {
      final context = await pumpContext(tester);
      final contextData = <String, dynamic>{'formData': {}};

      final result = await Executor(
        logEvent: (_, __) async => throw StateError('queue unavailable'),
      ).execute(action({'name': 'stock_submitted'}), context, contextData);
      await tester.pump();

      expect(result, same(contextData));
    });

    test('is registered for LOG_ANALYTICS_EVENT', () {
      expect(
        ActionExecutorRegistry().getExecutor('LOG_ANALYTICS_EVENT'),
        isA<AnalyticsEventExecutor>(),
      );
    });
  });
}
