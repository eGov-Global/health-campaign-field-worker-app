import 'package:auto_route/auto_route.dart';
import 'package:digit_crud_bloc/digit_crud_bloc.dart';
import 'package:digit_flow_builder/blocs/app_localization.dart';
import 'package:digit_flow_builder/data/digit_crud_service.dart';
import 'package:digit_flow_builder/flow_builder.dart';
import 'package:digit_flow_builder/router/flow_builder_routes.gm.dart';
import 'package:digit_forms_engine/forms_engine.dart';
import 'package:digit_ui_components/digit_components.dart';
import 'package:digit_ui_components/widgets/atoms/digit_back_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/sampleJsonConfigs/closed_household.dart';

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

/// Same shape as the app: Home -> CurrentBoundary -> flow pages.
class _TestRouter extends RootStackRouter {
  @override
  final Map<String, PageFactory> pagesMap = {
    'HomeRoute': (data) => AutoRoutePage<void>(
        routeData: data, child: const Scaffold(body: Text('HOME PAGE'))),
    'CurrentBoundaryRoute': (data) => AutoRoutePage<void>(
        routeData: data,
        child: Builder(builder: (context) {
          NavigationRegistry.setupNavigation(context);
          return const Scaffold(body: Text('BOUNDARY PAGE'));
        })),
    FlowBuilderHomeRoute.name: (data) {
      final args = data.argsAs<FlowBuilderHomeRouteArgs>();
      return AutoRoutePage<void>(
        routeData: data,
        child: FlowBuilderHomePage(pageName: args.pageName),
      );
    },
  };

  @override
  List<AutoRoute> get routes => [
        AutoRoute(page: const PageInfo<void>('HomeRoute'), path: '/'),
        AutoRoute(
            page: const PageInfo<void>('CurrentBoundaryRoute'),
            path: '/boundary'),
        AutoRoute(page: FlowBuilderHomeRoute.page, path: '/flow/:pageName'),
      ];
}

void main() {
  final flows = [
    for (final flow in sampleCloseHouseholdFlows['flows'] as List)
      // The searches and id pool need the app's data layer.
      {...Map<String, dynamic>.from(flow as Map), 'initActions': <dynamic>[]},
  ];

  Future<void> openPage(WidgetTester tester, String pageName) async {
    // Wide enough for the untranslated label keys shown in tests.
    tester.view.physicalSize = const Size(2400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    CrudBlocSingleton().setData(
      crudService: _FakeCrudService(),
      dynamicEntityModelListener: EntityModelMapMapper(),
    );
    WidgetRegistry.initialize();
    FlowRegistry.setConfig(flows);

    final router = _TestRouter();
    await tester.pumpWidget(BlocProvider(
      create: (_) => FormsBloc(),
      child: MaterialApp.router(
        theme: DigitTheme.instance.mobileTheme,
        localizationsDelegates: const [
          _Localization(),
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        routerConfig: router.config(),
      ),
    ));
    await tester.pumpAndSettle();
    router.pushNamed('/boundary');
    await tester.pumpAndSettle();
    router.push(FlowBuilderHomeRoute(pageName: pageName));
    await tester.pumpAndSettle();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  final successPage = find.text('CLOSEHOUSEHOLD_CLOSEHOUSEHOLDSUCCESS_HEADING');
  final homePage = find.text('HOME PAGE');
  final boundaryPage = find.text('BOUNDARY PAGE');

  group('summary page', () {
    testWidgets('has no back link and system back returns to Home',
        (tester) async {
      await openPage(tester, 'closedHouseholdSummary');
      expect(find.byType(DigitBackButton), findsNothing);

      await systemBack(tester);
      expect(homePage, findsOneWidget);
      expect(boundaryPage, findsNothing);
    });

    testWidgets('submit opens the success page on top of the boundary page',
        (tester) async {
      await openPage(tester, 'closedHouseholdSummary');
      await tester.tap(find.byType(DigitButton));
      await tester.pumpAndSettle();
      expect(successPage, findsOneWidget);

      // The flow's own navigation must still work from there.
      await systemBack(tester);
      expect(boundaryPage, findsOneWidget);
    });
  });

  testWidgets('success page keeps its back link and default system back',
      (tester) async {
    await openPage(tester, 'closeHouseholdSuccess');
    expect(successPage, findsOneWidget);
    expect(find.byType(DigitBackButton), findsOneWidget);

    await systemBack(tester);
    expect(boundaryPage, findsOneWidget);
  });
}
