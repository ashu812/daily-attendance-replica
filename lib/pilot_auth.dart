import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

const _usbOrigin = 'http://127.0.0.1:8787';
final _tokenFormat = RegExp(r'^[A-Za-z0-9_-]{43}$');
final _accountFormat = RegExp(r'^[a-f0-9]{64}$');

class PilotProblem implements Exception {
  const PilotProblem(this.code);
  final String code;

  String get message => switch (code) {
    'testers_not_configured' => 'The pilot tester list has not been saved yet.',
    'tester_not_invited' => 'This number isn’t invited to the pilot.',
    'number_not_verified' =>
      'Truecaller did not return a verified phone number.',
    'expired_attempt' => 'This sign-in attempt expired. Please try again.',
    'sign_in_required' => 'Your session ended. Please sign in again.',
    'truecaller_rejected' =>
      'Truecaller rejected this sign-in. Please try again.',
    'truecaller_unavailable' => 'Truecaller is temporarily unavailable.',
    'try_again' => 'Too many sign-in attempts. Please try again shortly.',
    'sign_in_not_configured' => 'Sign-in is not configured for this build.',
    _ =>
      'The sign-in service is unavailable. Check your connection and try again.',
  };

  bool get sessionRejected => switch (code) {
    'sign_in_required' || 'tester_not_invited' => true,
    _ => false,
  };

  bool get canUseOffline => switch (code) {
    'sign_in_unavailable' || 'testers_not_configured' || 'try_again' => true,
    _ => false,
  };
}

class PilotSession {
  PilotSession._(this.token, this.account, this.expires);

  factory PilotSession.fromResponse(
    Map<String, Object?> body, [
    String? token,
  ]) {
    final session = _parse(body, token);
    if (session == null || !session.expires.isAfter(DateTime.now())) {
      throw const PilotProblem('sign_in_unavailable');
    }
    return session;
  }

  static PilotSession? _parse(Map<String, Object?> body, [String? savedToken]) {
    final token = savedToken ?? body['token'];
    final account = body['account'];
    final expires = body['expires'];
    if (token is! String ||
        !_tokenFormat.hasMatch(token) ||
        account is! String ||
        !_accountFormat.hasMatch(account) ||
        expires is! int ||
        expires <= 0 ||
        expires > 8640000000000000) {
      return null;
    }
    return PilotSession._(
      token,
      account,
      DateTime.fromMillisecondsSinceEpoch(expires, isUtc: true),
    );
  }

  final String token, account;
  final DateTime expires;
}

class SavedPilotSession {
  SavedPilotSession._(this.token, [this._session]);

  final String token;
  final PilotSession? _session;

  String? get account => _session?.account;

  PilotSession? get verified {
    final session = _session;
    return session != null && session.expires.isAfter(DateTime.now())
        ? session
        : null;
  }
}

class PilotAuth {
  PilotAuth({
    String address = const String.fromEnvironment('DAILY_ATTENDANCE_AUTH_URL'),
  }) : _address = _parseAddress(address);

  static const _device = MethodChannel('daily_attendance/device');
  static const _maxResponseBytes = 32 * 1024;
  final Uri? _address;
  final _clients = <HttpClient>{};
  bool _disposed = false;

  static Uri? _parseAddress(String value) {
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        !uri.hasAuthority ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        !(uri.scheme == 'https' ||
            (uri.scheme == 'http' && uri.host == '127.0.0.1'))) {
      return null;
    }
    final normalized = uri.normalizePath();
    return normalized.replace(
      path: normalized.path.replaceFirst(RegExp(r'/+$'), ''),
    );
  }

  Future<({String state, String challenge})> start() async {
    final response = await _request('POST', '/auth/start');
    final state = response['state'];
    final challenge = response['challenge'];
    if (state is! String || challenge is! String) {
      throw const PilotProblem('sign_in_unavailable');
    }
    return (state: state, challenge: challenge);
  }

  Future<PilotSession> complete(String state, String code) async {
    final response = await _request(
      'POST',
      '/auth/complete',
      body: {'state': state, 'code': code},
    );
    return PilotSession.fromResponse(response);
  }

  Future<SavedPilotSession?> readSaved() async {
    final address = _address?.toString();
    if (address == null) return null;
    final stored = await _device.invokeMethod<Object?>('readPilotSession');
    if (stored is! String) return null;
    // Only the USB backend issued tokens from earlier builds.
    if (address == _usbOrigin && _tokenFormat.hasMatch(stored)) {
      return SavedPilotSession._(stored);
    }
    try {
      final record = jsonDecode(stored);
      if (record is! Map<String, Object?> ||
          record['version'] != 1 ||
          record['issuer'] != address) {
        return null;
      }
      final session = PilotSession._parse(record);
      return session == null
          ? null
          : SavedPilotSession._(session.token, session);
    } on FormatException {
      return null;
    }
  }

  Future<void> save(PilotSession session) async {
    final address = _address?.toString();
    if (address == null) throw const PilotProblem('sign_in_not_configured');
    final record = jsonEncode({
      'version': 1,
      'issuer': address,
      'token': session.token,
      'account': session.account,
      'expires': session.expires.millisecondsSinceEpoch,
    });
    await _device.invokeMethod<void>('savePilotSession', {'session': record});
  }

  Future<void> clear() => _device.invokeMethod<void>('clearPilotSession');

  Future<PilotSession> check(String token) async {
    final response = await _request('GET', '/auth/session', token: token);
    return PilotSession.fromResponse(response, token);
  }

  Future<void> revoke(PilotSession session) async {
    await _request('POST', '/auth/logout', token: session.token);
  }

  Future<Map<String, Object?>> _request(
    String method,
    String path, {
    String? token,
    Map<String, String>? body,
  }) async {
    final address = _address;
    if (address == null) throw const PilotProblem('sign_in_not_configured');
    if (_disposed) throw const PilotProblem('sign_in_unavailable');
    final checkingSession = path == '/auth/session';
    final timeout = Duration(seconds: checkingSession ? 4 : 28);
    final client = HttpClient()
      ..connectionTimeout = checkingSession
          ? timeout
          : const Duration(seconds: 6);
    _clients.add(client);

    Future<Map<String, Object?>> send() async {
      final endpoint = address.replace(path: '${address.path}$path');
      final request = await client.openUrl(method, endpoint);
      request.followRedirects = false;
      if (token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (bytes.length + chunk.length > _maxResponseBytes) {
          throw const PilotProblem('sign_in_unavailable');
        }
        bytes.add(chunk);
      }
      final data = jsonDecode(utf8.decode(bytes.takeBytes()));
      if (data is! Map<String, Object?>) {
        throw const PilotProblem('sign_in_unavailable');
      }
      if (response.statusCode != HttpStatus.ok) {
        final error = data['error'];
        if (checkingSession) {
          throw switch ((response.statusCode, error)) {
            (401, 'sign_in_required') => const PilotProblem('sign_in_required'),
            (403, 'tester_not_invited') => const PilotProblem(
              'tester_not_invited',
            ),
            (503, 'testers_not_configured') => const PilotProblem(
              'testers_not_configured',
            ),
            (429, 'try_again') => const PilotProblem('try_again'),
            _ => const PilotProblem('sign_in_unavailable'),
          };
        }
        throw PilotProblem(error is String ? error : 'sign_in_unavailable');
      }
      return data;
    }

    try {
      return await send().timeout(timeout);
    } on PilotProblem {
      rethrow;
    } on Exception {
      throw const PilotProblem('sign_in_unavailable');
    } finally {
      client.close(force: true);
      _clients.remove(client);
    }
  }

  void dispose() {
    _disposed = true;
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
  }
}
