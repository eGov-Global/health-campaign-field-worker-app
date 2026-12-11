import 'package:digit_data_model/data_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:isar/isar.dart';

import '../blocs/auth/auth.dart';
import '../blocs/localization/localization.dart';
import '../blocs/push_notification/push_notification.dart';
import '../data/local_store/app_shared_preferences.dart';
import '../data/local_store/no_sql/schema/service_registry.dart';
import 'constants.dart';
import 'environment_config.dart';

/// Logs the user out and returns the app to the login screen.
///
/// Unregisters push notifications, resets the boundary selection, reloads
/// the home localization modules and clears the session. Used by the
/// drawer's Logout button and the session-expired sync dialog.
Future<void> performLogout(BuildContext context) async {
  final isar = context.read<Isar>();
  final serviceRegistry = await isar.serviceRegistrys.where().findAll();
  final apiEndPoint = Constants.getNotificationEndPoint(
    serviceRegistry: serviceRegistry,
    service: 'NOTIFICATION',
    action: ApiOperation.unRegister.toValue(),
    entityName: 'NotificationToken',
  );

  if (!context.mounted) return;

  context.read<PushNotificationBloc>().add(
        PushNotificationEvent.logout(apiEndPoint: apiEndPoint),
      );
  context.read<BoundaryBloc>().add(const BoundaryResetEvent());
  context.read<LocalizationBloc>().add(
        LocalizationEvent.onLoadLocalization(
          module: Constants.homeLocalizationModules.join(','),
          tenantId: envConfig.variables.tenantId,
          locale: AppSharedPreferences().getSelectedLocale ?? '',
          path: Constants.localizationApiPath,
        ),
      );
  context.read<AuthBloc>().add(const AuthLogoutEvent());
}
