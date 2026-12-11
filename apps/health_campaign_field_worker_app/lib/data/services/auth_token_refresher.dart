import 'dart:async';

import 'package:digit_data_model/data_model.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:isar/isar.dart';
import 'package:recase/recase.dart';

import '../../utils/environment_config.dart';
import '../local_store/no_sql/schema/service_registry.dart';
import '../local_store/secure_store/secure_store.dart';
import '../repositories/remote/auth.dart';

/// Gets a new access token with the stored refresh token after the server
/// rejects the current one.
///
/// Only one refresh runs at a time. Requests that fail while it runs wait
/// for its result, so a sync batch that fails all at once makes a single
/// refresh call. Each isolate (app and background sync) has its own
/// refresher; both read and write the same secure storage.
class AuthTokenRefresher {
  final Dio _dio;
  final LocalSecureStore _localSecureStore;
  final Future<String?> Function() _tokenPath;
  final String Function() _tenantId;

  Future<String?>? _inFlight;

  AuthTokenRefresher(
    this._dio, {
    LocalSecureStore? localSecureStore,
    Future<String?> Function()? tokenPath,
    String Function()? tenantId,
  })  : _localSecureStore = localSecureStore ?? LocalSecureStore.instance,
        _tokenPath = tokenPath ?? _tokenPathFromServiceRegistry,
        _tenantId = tenantId ?? (() => envConfig.variables.tenantId);

  /// Returns the access token to retry a request with after the server
  /// rejected [rejectedToken], or null if no valid token can be obtained.
  ///
  /// If the stored token is already different (another request refreshed
  /// it), that token is returned without calling the server.
  Future<String?> accessTokenAfterRejection(String rejectedToken) async {
    final storedToken = await _localSecureStore.accessToken;
    if (storedToken != null && storedToken != rejectedToken) {
      return storedToken;
    }

    return _inFlight ??= _refresh().whenComplete(() => _inFlight = null);
  }

  Future<String?> _refresh() async {
    try {
      final refreshToken = await _localSecureStore.refreshToken;
      final tokenPath = await _tokenPath();
      if (refreshToken == null || tokenPath == null || tokenPath.isEmpty) {
        return null;
      }

      final tokens = await AuthRepository(_dio, loginPath: tokenPath)
          .refreshAuthToken(
        refreshToken: refreshToken,
        tenantId: _tenantId(),
      );

      await _localSecureStore.setAuthTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken ?? refreshToken,
      );

      return tokens.accessToken;
    } catch (error) {
      // An expired or revoked refresh token lands here. The caller passes
      // the original 401 on, so the user sees the session-expired message.
      debugPrint('AuthTokenRefresher: refresh failed: $error');
      return null;
    }
  }
}

/// The login (OAuth token) path from the MDMS service registry stored in
/// Isar, the same source login and background sync use.
Future<String?> _tokenPathFromServiceRegistry() async {
  final isar = Isar.getInstance('HCM');
  if (isar == null) return null;

  final registries = await isar.serviceRegistrys.where().findAll();
  for (final registry in registries) {
    for (final action in registry.actions) {
      if (action.entityName.camelCase == DataModelType.user.name &&
          action.action.camelCase == ApiOperation.login.name) {
        return action.path;
      }
    }
  }
  return null;
}
