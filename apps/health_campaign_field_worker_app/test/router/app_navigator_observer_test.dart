import 'package:digit_flow_builder/router/flow_builder_routes.gm.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/router/app_navigator_observer.dart';

void main() {
  group('AppRouterObserver.analyticsScreenName', () {
    test('uses the route name for regular routes', () {
      expect(
        AppRouterObserver.analyticsScreenName(
          const RouteSettings(name: 'HomeRoute'),
        ),
        'HomeRoute',
      );
    });

    test('appends the page name for flow builder routes', () {
      expect(
        AppRouterObserver.analyticsScreenName(
          const RouteSettings(
            name: FlowBuilderHomeRoute.name,
            arguments: FlowBuilderHomeRouteArgs(pageName: 'householdSearch'),
          ),
        ),
        'FlowBuilderHomeRoute/householdSearch',
      );
    });

    test('falls back to the route name when flow args are missing', () {
      expect(
        AppRouterObserver.analyticsScreenName(
          const RouteSettings(name: FlowBuilderHomeRoute.name),
        ),
        FlowBuilderHomeRoute.name,
      );
    });

    test('returns null for unnamed routes', () {
      expect(
        AppRouterObserver.analyticsScreenName(const RouteSettings()),
        isNull,
      );
    });
  });
}
