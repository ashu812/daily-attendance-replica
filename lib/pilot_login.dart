import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:truecaller_sdk/truecaller_sdk.dart';

import 'pilot_auth.dart';
import 'settings.dart';
import 'ui.dart';

class PilotLoginPage extends StatefulWidget {
  const PilotLoginPage({
    super.key,
    required this.auth,
    required this.language,
    required this.onLanguage,
    required this.onSignedIn,
    required this.autoStart,
    this.message,
  });

  final PilotAuth auth;
  final String language;
  final ValueChanged<String> onLanguage;
  final Future<void> Function(PilotSession) onSignedIn;
  final bool autoStart;
  final String? message;

  @override
  State<PilotLoginPage> createState() => _PilotLoginPageState();
}

class _PilotLoginPageState extends State<PilotLoginPage> {
  StreamSubscription<TcSdkCallback>? _callback;
  Timer? _consentTimer;
  String? _pendingState, _message;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_start(automatic: true));
      });
    }
  }

  @override
  void dispose() {
    _callback?.cancel();
    _consentTimer?.cancel();
    super.dispose();
  }

  void _finish([String message = '']) {
    _pendingState = null;
    _consentTimer?.cancel();
    if (mounted) {
      setState(() {
        _working = false;
        _message = message;
      });
    }
  }

  // The Flutter plugin sends these calls on a FIFO channel but does not
  // complete their successful method-channel replies.
  void _send(Future<dynamic> command) {
    unawaited(
      command.then<void>(
        (_) {},
        onError: (Object error, StackTrace trace) {
          if (_working) _finish('Truecaller could not open. Please try again.');
        },
      ),
    );
  }

  Future<void> _start({bool automatic = false}) async {
    if (_working) return;
    setState(() {
      _working = true;
      _message = '';
    });
    try {
      _callback ??= TcSdk.streamCallbackData.listen(
        _onTruecaller,
        onError: (Object error) {
          if (_working) {
            _finish(
              'Truecaller sent an unreadable sign-in response. Please try again.',
            );
          }
        },
      );
      _send(
        TcSdk.initializeSDK(
          sdkOption: TcSdkOptions.OPTION_VERIFY_ONLY_TC_USERS,
          ctaText: TcSdkOptions.CTA_TEXT_PROCEED,
          footerType: TcSdkOptions.FOOTER_TYPE_LATER,
        ),
      );
      final usable = await TcSdk.isOAuthFlowUsable.timeout(
        const Duration(seconds: 8),
      );
      if (!mounted || !_working) return;
      if (usable != true) {
        _finish(
          automatic
              ? ''
              : 'Open Truecaller and sign in with your approved number first.',
        );
        return;
      }
      final attempt = await widget.auth.start();
      if (!mounted || !_working) return;
      if (automatic &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        _finish();
        return;
      }
      _pendingState = attempt.state;
      _send(TcSdk.setLocale(_consentLanguage(widget.language)));
      _send(TcSdk.setOAuthState(attempt.state));
      _send(TcSdk.setOAuthScopes(['openid', 'phone', 'profile']));
      _send(TcSdk.setCodeChallenge(attempt.challenge));
      _send(TcSdk.getAuthorizationCode);
      _consentTimer = Timer(
        const Duration(minutes: 3),
        () => _finish('This sign-in attempt expired. Please try again.'),
      );
    } on PilotProblem catch (problem) {
      _finish(problem.message);
    } catch (_) {
      _finish('Truecaller could not open. Please try again.');
    }
  }

  String _consentLanguage(String language) =>
      const {
        'en',
        'hi',
        'mr',
        'te',
        'ml',
        'pa',
        'ta',
        'bn',
        'kn',
      }.contains(language)
      ? language
      : 'en';

  Future<void> _onTruecaller(TcSdkCallback callback) async {
    final expected = _pendingState;
    if (expected == null || !mounted) return;
    if (callback.result != TcSdkCallbackResult.success) {
      final error = callback.error;
      final code = error?.code;
      if (code != null && code > 10000) {
        final reason = (error?.message ?? '')
            .replaceAll(RegExp(r'[\w.+-]+@[\w.-]+'), '[redacted]')
            .replaceAll(RegExp(r'\+?\d[\d ()-]{8,}\d'), '[redacted]')
            .replaceAll(RegExp(r'[A-Za-z0-9_-]{25,}'), '[redacted]');
        if (reason.isNotEmpty && reason.length <= 140) {
          _finish('Truecaller returned code $code. $reason');
          return;
        }
      }
      _finish(switch (code) {
        2 || 11 || 14 => 'Sign-in was canceled.',
        5 || 10 => 'Open Truecaller and check that your number is verified.',
        12 => 'Truecaller rejected the Android credential (code 12).',
        null => 'Truecaller could not complete sign-in. Please try again.',
        _ => 'Truecaller could not complete sign-in (code $code).',
      });
      return;
    }
    final data = callback.tcOAuthData;
    if (data == null || data.state != expected) {
      _finish('This sign-in request could not be verified. Please try again.');
      return;
    }
    _pendingState = null;
    _consentTimer?.cancel();
    try {
      final session = await widget.auth.complete(
        expected,
        data.authorizationCode,
      );
      if (mounted) await widget.onSignedIn(session);
    } on PilotProblem catch (problem) {
      _finish(problem.message);
    } catch (_) {
      _finish('$appName could not open your account. Please try again.');
    }
  }

  Future<void> _chooseLanguage() async {
    final language = await sheet<String>(
      context,
      LanguagePicker(current: widget.language),
      padding: const EdgeInsets.fromLTRB(32, 11, 32, 24),
    );
    if (language != null && mounted) widget.onLanguage(language);
  }

  @override
  Widget build(BuildContext context) {
    final message = _message ?? widget.message;
    final hasMessage = message != null && message.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        actionsPadding: const EdgeInsets.only(right: 8),
        actions: [
          TextButton(
            onPressed: _working ? null : _chooseLanguage,
            style: TextButton.styleFrom(
              foregroundColor: blue,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 48),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  languages[widget.language]?.$2 ?? 'English',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Icon(Icons.arrow_drop_down, size: 24),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: viewport.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 4),
                      Container(
                        height: (viewport.maxHeight * .38).clamp(170.0, 300.0),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: const Color(0xfff5f5f5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Image.asset(
                          'assets/laborbook_logo.png',
                          width: 150,
                          height: 150,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          children: [
                            Text(
                              context.tr('Welcome to $appName'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 24,
                                height: 1.2,
                                color: blue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              context.tr('Track Attendance Effortlessly'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 16,
                                height: 1.375,
                                color: Color(0xff616161),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(16),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x16000000),
                          blurRadius: 12,
                          offset: Offset(0, -3),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Opacity(
                              opacity: .8,
                              child: Image.asset(
                                'assets/safe_n_secure.png',
                                width: 64,
                                height: 64,
                                semanticLabel: context.tr(
                                  '100% safe and secure',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            alignment: Alignment.center,
                            constraints: const BoxConstraints(minHeight: 56),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(
                                color: const Color(0xffdddddd),
                                width: 1.5,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Semantics(
                              liveRegion: hasMessage,
                              child: Text(
                                context.tr(
                                  message?.isNotEmpty == true
                                      ? message!
                                      : 'Sign in with your approved Truecaller number',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: hasMessage ? red : muted,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          BookButton(
                            _working
                                ? 'Signing in…'
                                : 'Continue with Truecaller',
                            _working ? null : _start,
                            height: 50,
                            fontSize: 16,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
