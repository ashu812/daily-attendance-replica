import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_book/pilot_auth.dart';

const _channel = MethodChannel('daily_attendance/device');
const _usb = 'http://127.0.0.1:8787';
final _token = List.filled(43, 'b').join();
final _account = List.filled(64, 'c').join();

class _RealHttp extends HttpOverrides {}

Map<String, Object?> _sessionBody({String? account, DateTime? expires}) => {
  'account': account ?? _account,
  'expires': (expires ?? DateTime.now().add(const Duration(hours: 1)))
      .millisecondsSinceEpoch,
};

Future<T> _withBackend<T>(
  Future<T> Function(PilotAuth) use,
  FutureOr<void> Function(HttpRequest) reply,
) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen(reply);
  final auth = PilotAuth(address: 'http://127.0.0.1:${server.port}/pilot/');
  try {
    return await HttpOverrides.runWithHttpOverrides(
      () => use(auth),
      _RealHttp(),
    );
  } finally {
    auth.dispose();
    await server.close(force: true);
  }
}

Matcher _failure({required bool rejected, required bool offline}) =>
    isA<PilotProblem>()
        .having((error) => error.sessionRejected, 'sessionRejected', rejected)
        .having((error) => error.canUseOffline, 'canUseOffline', offline);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? stored;

  setUp(() {
    stored = null;
    messenger.setMockMethodCallHandler(_channel, (call) async {
      switch (call.method) {
        case 'readPilotSession':
          return stored;
        case 'savePilotSession':
          stored = call.arguments['session'] as String;
        case 'clearPilotSession':
          stored = null;
        default:
          throw MissingPluginException(call.method);
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(_channel, null));

  test('only the USB issuer can migrate a token-only cache', () async {
    final pilot = PilotAuth(address: _usb);
    final hosted = PilotAuth(address: 'https://attendance.invalid');
    addTearDown(pilot.dispose);
    addTearDown(hosted.dispose);
    stored = _token;
    final legacy = await pilot.readSaved();
    expect(legacy?.token, _token);
    expect(legacy?.verified, isNull);
    expect(await hosted.readSaved(), isNull);
  });

  test(
    'cache is isolated by issuer and covers only unexpired sessions',
    () async {
      final pilot = PilotAuth(address: '$_usb/');
      final hosted = PilotAuth(address: 'https://attendance.invalid');
      addTearDown(pilot.dispose);
      addTearDown(hosted.dispose);
      final session = PilotSession.fromResponse(_sessionBody(), _token);
      await pilot.save(session);
      expect((await pilot.readSaved())?.verified?.account, _account);
      expect((await pilot.readSaved())?.verified?.expires, session.expires);
      expect(await hosted.readSaved(), isNull);

      final old = jsonDecode(stored!) as Map<String, Object?>;
      old['expires'] = DateTime.now()
          .subtract(const Duration(seconds: 1))
          .millisecondsSinceEpoch;
      stored = jsonEncode(old);
      final expired = await pilot.readSaved();
      expect(expired?.token, _token);
      expect(expired?.account, _account);
      expect(expired?.verified, isNull);
      await pilot.clear();
      expect(await pilot.readSaved(), isNull);
    },
  );

  test('cleartext auth requires explicit USB loopback', () async {
    for (final address in [
      '',
      'http://attendance.invalid',
      'https://name:password@attendance.invalid',
      'https://attendance.invalid?other=path',
    ]) {
      final auth = PilotAuth(address: address);
      addTearDown(auth.dispose);
      await expectLater(
        auth.check(_token),
        throwsA(
          isA<PilotProblem>().having(
            (problem) => problem.code,
            'code',
            'sign_in_not_configured',
          ),
        ),
      );
    }
  });

  test('checks bearer sessions at the configured HTTPS proxy path', () async {
    final paths = <String>[];
    final credentials = <String?>[];
    await _withBackend(
      (auth) async => expect((await auth.check(_token)).account, _account),
      (request) {
        paths.add(request.uri.path);
        credentials.add(request.headers.value(HttpHeaders.authorizationHeader));
        request.response.write(jsonEncode(_sessionBody()));
        return request.response.close();
      },
    );
    expect(paths, ['/pilot/auth/session']);
    expect(credentials, ['Bearer $_token']);
  });

  test('only explicit denials invalidate a saved session', () async {
    for (final (status, payload, rejected) in [
      (401, '{"error":"sign_in_required"}', true),
      (403, '{"error":"tester_not_invited"}', true),
      (503, '{"error":"sign_in_required"}', false),
      (503, '{"error":"testers_not_configured"}', false),
      (200, '{"account":42,"expires":42}', false),
      (200, '{', false),
    ]) {
      await _withBackend(
        (auth) => expectLater(
          auth.check(_token),
          throwsA(_failure(rejected: rejected, offline: !rejected)),
        ),
        (request) {
          request.response
            ..statusCode = status
            ..write(payload);
          return request.response.close();
        },
      );
    }
  });

  test('session probe also times out if the response body stalls', () async {
    await _withBackend(
      (auth) async {
        final elapsed = Stopwatch()..start();
        await expectLater(
          auth.check(_token),
          throwsA(_failure(rejected: false, offline: true)),
        );
        expect(elapsed.elapsed, lessThan(const Duration(seconds: 7)));
      },
      (request) {
        request.response.write('{');
        return request.response.flush();
      },
    );
  });
}
