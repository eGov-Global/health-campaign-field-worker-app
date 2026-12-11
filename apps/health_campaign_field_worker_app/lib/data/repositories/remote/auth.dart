import 'dart:async';

import 'package:digit_data_model/models/entities/user_action.dart';
import 'package:dio/dio.dart';

import '../../../models/auth/auth_model.dart';

class AuthRepository {
  final Dio _client;
  final String loginPath;

  const AuthRepository(this._client, {required this.loginPath});

  /// Headers for the OAuth token endpoint ([loginPath]): a form body and
  /// the `egov-user-client` Basic credentials.
  static const _tokenRequestHeaders = <String, String>{
    "content-type": 'application/x-www-form-urlencoded',
    "Access-Control-Allow-Origin": "*",
    "authorization": "Basic ZWdvdi11c2VyLWNsaWVudDo=",
  };

  static String _encodeForm(Map<String, dynamic> fields) => fields.entries
      .map((e) =>
          '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value.toString())}')
      .join('&');

  Future<AuthModel> fetchAuthToken({required LoginModel loginModel}) async {
    final response = await _client.post(
      loginPath,
      data: _encodeForm(loginModel.toJson()),
      options: Options(headers: _tokenRequestHeaders),
    );

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid response');
    }

    try {
      return AuthModel.fromJson(data);
    } catch (error) {
      rethrow;
    }
  }

  /// Exchanges [refreshToken] for a new access token, using the same
  /// endpoint as login with `grant_type=refresh_token`.
  ///
  /// The returned `refreshToken` is null when the server doesn't send a
  /// new one; the caller then keeps using the old refresh token.
  Future<({String accessToken, String? refreshToken})> refreshAuthToken({
    required String refreshToken,
    required String tenantId,
  }) async {
    final response = await _client.post(
      loginPath,
      data: _encodeForm({
        'grant_type': 'refresh_token',
        'refresh_token': refreshToken,
        // Same values the password login sends (see LoginModel).
        'scope': 'read',
        'tenantId': tenantId,
        'userType': 'EMPLOYEE',
      }),
      options: Options(headers: _tokenRequestHeaders),
    );

    final data = response.data;
    if (data is! Map) {
      throw Exception('Invalid refresh token response');
    }

    final accessToken = data['access_token'];
    if (accessToken is! String || accessToken.isEmpty) {
      throw Exception('Refresh token response has no access_token');
    }

    final newRefreshToken = data['refresh_token'];
    return (
      accessToken: accessToken,
      refreshToken: newRefreshToken is String && newRefreshToken.isNotEmpty
          ? newRefreshToken
          : null,
    );
  }

  Future logOutUser({
    Map<String, String>? queryParameters,
    dynamic body,
    required String logoutPath,
  }) async {
    try {
      await _client.post(
        logoutPath,
        queryParameters: queryParameters,
        data: body ?? {},
      );
    } catch (error) {
      rethrow;
    }
  }

  Future<ValidateResponseModel> isLoggedInOnOtherDevice({
    required String endpoint,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(endpoint, data: payload);
    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid response');
    }

    try {
      return ValidateResponseModel.fromJson(data);
    } catch (error) {
      rethrow;
    }
  }

  Future<AuthModel> switchDevice({
    required String endpoint,
    required Map<String, dynamic> payload,
  }) async {
    final response = await _client.post(endpoint, data: payload);

    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw Exception('Invalid response');
    }

    try {
      return AuthModel.fromJson(data);
    } catch (error) {
      rethrow;
    }
  }

  Future<void> switchDeviceUserAction({
    required String endpoint,
    required UserActionModel userActionModel,
  }) async {
    if (userActionModel.tenantId == null) {
      throw ArgumentError('tenantId is required for switchDeviceUserAction');
    }
    try {
      await _client.post(
        endpoint,
        data: {
          "UserActions": [
            userActionModel.toMap(),
          ],
        },
        queryParameters: {
          "tenantId": userActionModel.tenantId!,
        },
        options: Options(headers: {
          "content-type": 'application/json',
        }),
      );
    } catch (error) {
      rethrow;
    }
  }
}
