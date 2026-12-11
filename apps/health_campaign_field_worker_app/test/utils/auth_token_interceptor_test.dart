import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:health_campaign_field_worker_app/data/local_store/secure_store/secure_store.dart';
import 'package:health_campaign_field_worker_app/data/repositories/api_interceptors.dart';
import 'package:health_campaign_field_worker_app/data/services/auth_token_refresher.dart';
import 'package:health_campaign_field_worker_app/utils/environment_config.dart';
import 'package:mocktail/mocktail.dart';

class _MockSecureStore extends Mock implements LocalSecureStore {}

const _tokenPath = '/user/oauth/token';

/// API calls succeed only with [validToken]. The token endpoint swaps
/// refresh token `refresh-1` for access token `new-access`.
class _FakeServer implements HttpClientAdapter {
  String validToken = 'new-access';
  bool refreshSucceeds = true;
  bool alwaysReject = false;
  int refreshCalls = 0;
  final sentTokens = <Object?>[];
  Map<String, String> lastRefreshForm = {};

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == _tokenPath) {
      refreshCalls++;
      lastRefreshForm = Uri.splitQueryString(options.data as String);
      // Long enough for concurrent 401s to arrive while it runs.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (!refreshSucceeds || lastRefreshForm['refresh_token'] != 'refresh-1') {
        return _json(400, {'error': 'invalid_grant'});
      }
      return _json(200, {
        'access_token': 'new-access',
        'refresh_token': 'refresh-2',
      });
    }

    final data = options.data;
    if (data is! Map) return _json(401, {'error': 'no token'});

    final token = (data['RequestInfo'] as Map)['authToken'];
    sentTokens.add(token);
    if (alwaysReject || token != validToken) {
      return _json(401, {'error': 'InvalidAccessTokenException'});
    }
    return _json(200, {'ok': true});
  }

  ResponseBody _json(int status, Map<String, Object> body) =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeServer server;
  late _MockSecureStore store;
  late Dio dio;
  late String storedAccessToken;
  late String storedRefreshToken;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await envConfig.initialize();
  });

  setUp(() {
    server = _FakeServer();
    store = _MockSecureStore();
    storedAccessToken = 'expired-access';
    storedRefreshToken = 'refresh-1';

    when(() => store.accessToken).thenAnswer((_) async => storedAccessToken);
    when(() => store.refreshToken).thenAnswer((_) async => storedRefreshToken);
    when(() => store.userRequestModel).thenAnswer((_) async => null);
    when(() => store.setAuthTokens(
          accessToken: any(named: 'accessToken'),
          refreshToken: any(named: 'refreshToken'),
        )).thenAnswer((invocation) async {
      storedAccessToken = invocation.namedArguments[#accessToken] as String;
      storedRefreshToken = invocation.namedArguments[#refreshToken] as String;
    });

    dio = Dio(BaseOptions(baseUrl: 'https://hcm.test'))
      ..httpClientAdapter = server;
    dio.interceptors.add(AuthTokenInterceptor(
      dio: dio,
      localSecureStore: store,
      refresher: AuthTokenRefresher(
        dio,
        localSecureStore: store,
        tokenPath: () async => _tokenPath,
        tenantId: () => 'tenant',
      ),
    ));
  });

  Future<Response<dynamic>> callApi() =>
      dio.post<dynamic>('/stock/v1/_search', data: <String, dynamic>{});

  test('refreshes the token on a 401 and retries the request', () async {
    final response = await callApi();

    expect(response.statusCode, 200);
    expect(server.refreshCalls, 1);
    expect(server.sentTokens, ['expired-access', 'new-access']);
    expect(server.lastRefreshForm['grant_type'], 'refresh_token');
    expect(storedAccessToken, 'new-access');
    expect(storedRefreshToken, 'refresh-2');
  });

  test('requests that fail together share one refresh', () async {
    final responses = await Future.wait([callApi(), callApi(), callApi()]);

    expect(responses.map((r) => r.statusCode), [200, 200, 200]);
    expect(server.refreshCalls, 1);
  });

  test('passes the 401 on when the refresh fails', () async {
    server.refreshSucceeds = false;

    await expectLater(
      callApi(),
      throwsA(isA<DioException>()
          .having((e) => e.response?.statusCode, 'statusCode', 401)),
    );
    expect(server.refreshCalls, 1);
    expect(server.sentTokens, ['expired-access']);
    expect(storedAccessToken, 'expired-access');
  });

  test('retries only once when the new token is rejected too', () async {
    server.alwaysReject = true;

    await expectLater(callApi(), throwsA(isA<DioException>()));
    expect(server.refreshCalls, 1);
    expect(server.sentTokens, ['expired-access', 'new-access']);
  });

  test('does not refresh for a request sent without a token', () async {
    await expectLater(
      dio.post<dynamic>('/other', data: 'form=body'),
      throwsA(isA<DioException>()),
    );
    expect(server.refreshCalls, 0);
  });
}
