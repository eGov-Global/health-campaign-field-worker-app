import 'package:auto_route/auto_route.dart';
import 'package:digit_crud_bloc/digit_crud_bloc.dart';
import 'package:digit_data_model/data_model.dart';
import 'package:digit_data_model/data_model.init.dart';
import 'package:digit_flow_builder/blocs/app_localization.dart';
import 'package:digit_flow_builder/blocs/wrapper/wrapper_builder.dart';
import 'package:digit_flow_builder/data/digit_crud_service.dart';
import 'package:digit_flow_builder/flow_builder.dart';
import 'package:digit_flow_builder/router/flow_builder_routes.gm.dart';
import 'package:digit_flow_builder/utils/function_registry.dart';
import 'package:digit_forms_engine/forms_engine.dart';
import 'package:digit_ui_components/digit_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/registration_bednet_flows.dart';

class _FakeCrudService extends Fake implements CrudService {
  @override
  void init() {}
}

class _Localization extends LocalizationsDelegate<FlowBuilderLocalization> {
  const _Localization();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<FlowBuilderLocalization> load(Locale locale) async =>
      FlowBuilderLocalization(locale, Future.value([]), []);

  @override
  bool shouldReload(_Localization old) => false;
}

class _TestRouter extends RootStackRouter {
  @override
  final Map<String, PageFactory> pagesMap = {
    FlowBuilderHomeRoute.name: (data) => AutoRoutePage<void>(
          routeData: data,
          child: const FlowBuilderHomePage(pageName: 'householdOverview'),
        ),
  };

  @override
  List<AutoRoute> get routes =>
      [AutoRoute(page: FlowBuilderHomeRoute.page, path: '/', initial: true)];
}

void main() {
  final overview = {
    ...Map<String, dynamic>.from((sampleBednetFlows['flows'] as List)
        .firstWhere((f) => f['name'] == 'householdOverview') as Map),
    // Needs the app's data layer.
    'initActions': <dynamic>[],
  };

  setUpAll(() {
    initializeMappers();
    initializeFunctionRegistry();
  });

  List<EntityModel> household(List<String> taskStatuses) => [
        HouseholdModel(clientReferenceId: 'h1', memberCount: 2),
        for (final id in ['head', 'other']) ...[
          HouseholdMemberModel(
            clientReferenceId: 'm-$id',
            householdClientReferenceId: 'h1',
            individualClientReferenceId: 'i-$id',
            isHeadOfHousehold: id == 'head',
          ),
          IndividualModel(
            clientReferenceId: 'i-$id',
            name: NameModel(givenName: id),
          ),
        ],
        ProjectBeneficiaryModel(
          clientReferenceId: 'pb1',
          beneficiaryClientReferenceId: 'h1',
          dateOfRegistration: 0,
        ),
        for (final (i, status) in taskStatuses.indexed)
          TaskModel(
            clientReferenceId: 't$i',
            projectBeneficiaryClientReferenceId: 'pb1',
            status: status,
          ),
      ];

  Future<void> openOverview(
      WidgetTester tester, List<String> taskStatuses) async {
    // Wide enough for the untranslated label keys shown in tests.
    tester.view.physicalSize = const Size(3000, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    CrudBlocSingleton().setData(
      crudService: _FakeCrudService(),
      dynamicEntityModelListener: EntityModelMapMapper(),
    );
    WidgetRegistry.initialize();
    FlowRegistry.setConfig([overview]);

    await tester.pumpWidget(BlocProvider(
      create: (_) => FormsBloc(),
      child: MaterialApp.router(
        theme: DigitTheme.instance.mobileTheme,
        localizationsDelegates: const [
          _Localization(),
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        routerConfig: _TestRouter().config(),
      ),
    ));
    await tester.pumpAndSettle();

    final wrapper = WrapperBuilder(
      household(taskStatuses),
      overview['wrapperConfig'] as Map<String, dynamic>,
      screenKey: 'householdOverview',
    ).build();
    FlowCrudStateRegistry()
        .update('householdOverview', FlowCrudState(stateWrapper: wrapper));
    await tester.pumpAndSettle();

    expect(find.text('head'), findsWidgets);
    expect(find.text('other'), findsWidgets);
  }

  /// Whether each button with [label] is enabled, in page order.
  List<bool> enabled(WidgetTester tester, String label) => tester
      .widgetList<DigitButton>(find.byType(DigitButton))
      .where((b) => b.label == label)
      .map((b) => !b.isDisabled)
      .toList();

  const editHousehold = 'REGISTRATION_EDIT_HOUSEHOLD_BUTTON_LABEL';
  // One per member: the head, then the other member.
  const editIndividual = 'REGISTRATION_EDIT_INDIVIDUAL_BUTTON_LABEL';

  for (final tasks in [
    ['ADMINISTRATION_SUCCESS'],
    ['DELIVERED'],
    // Any order, e.g. a closed household that was registered and delivered.
    ['ADMINISTRATION_SUCCESS', 'NOT_ADMINISTERED'],
    ['NOT_ADMINISTERED', 'ADMINISTRATION_SUCCESS'],
  ]) {
    testWidgets('locks the household and its head after delivery: $tasks',
        (tester) async {
      await openOverview(tester, tasks);
      expect(enabled(tester, editHousehold), [false]);
      expect(enabled(tester, editIndividual), [false, true]);
    });
  }

  for (final tasks in [
    <String>[],
    ['NOT_ADMINISTERED'],
    ['CLOSED_HOUSEHOLD'],
  ]) {
    testWidgets('keeps everything editable before delivery: $tasks',
        (tester) async {
      await openOverview(tester, tasks);
      expect(enabled(tester, editHousehold), [true]);
      expect(enabled(tester, editIndividual), [true, true]);
    });
  }
}
