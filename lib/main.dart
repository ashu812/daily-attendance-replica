import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'cashbook.dart';
import 'pilot_auth.dart';
import 'pilot_login.dart';
import 'reports.dart';
import 'settings.dart';
import 'staff.dart';
import 'store.dart';
import 'trial_offer.dart';
import 'ui.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  await initializeDateFormatting();
  runApp(AttendanceApp(english: await Labels.load('en')));
}

class AttendanceApp extends StatefulWidget {
  const AttendanceApp({super.key, required this.english});
  final Map<String, String> english;
  @override
  State<AttendanceApp> createState() => _AttendanceAppState();
}

class _AttendanceAppState extends State<AttendanceApp>
    with WidgetsBindingObserver {
  final auth = PilotAuth();
  PilotSession? _session;
  BookStore? _store;
  Timer? _sessionTimer;
  Timer? _expiryTimer;
  bool _starting = true;
  bool _openTruecallerOnLaunch = false;
  bool _showTrialAfterSignIn = false;
  bool _checkingSession = false;
  bool _signingOut = false;
  String? _loginMessage;
  late Map<String, String> translation = widget.english;
  String language = 'en';
  late final englishIds = {
    for (final entry in widget.english.entries)
      entry.value.trim().toLowerCase(): entry.key,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_restore());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionTimer?.cancel();
    _expiryTimer?.cancel();
    final store = _store;
    store?.removeListener(_onPrefsChanged);
    if (store != null) unawaited(store.close());
    auth.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_checkSession());
  }

  Future<void> _restore() async {
    try {
      final saved = await auth.readSaved();
      if (saved == null) {
        _openTruecallerOnLaunch = true;
        return;
      }
      final verified = saved.verified;
      if (verified == null) {
        final checked = await auth.check(saved.token);
        if (saved.account != null && saved.account != checked.account) {
          throw const PilotProblem('sign_in_required');
        }
        await _attach(checked);
      } else {
        await _attach(verified, persist: false);
        if (mounted) unawaited(_checkSession());
      }
    } on PilotProblem catch (problem) {
      if (problem.sessionRejected) {
        await _clearSavedSession();
        _openTruecallerOnLaunch = true;
      }
      _loginMessage = problem.message;
    } catch (_) {
      _loginMessage = '$appName could not restore your sign-in.';
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _attach(
    PilotSession session, {
    bool showTrialAfterSignIn = false,
    bool persist = true,
  }) async {
    if (!session.expires.isAfter(DateTime.now())) {
      throw const PilotProblem('sign_in_required');
    }
    final store = await BookStore.open(account: session.account);
    try {
      final next = store.preference('language', language);
      final nextLabels = next == 'en'
          ? widget.english
          : await Labels.load(next);
      if (persist) await auth.save(session);
      if (!mounted) {
        await store.close();
        return;
      }
      if (!session.expires.isAfter(DateTime.now())) {
        throw const PilotProblem('sign_in_required');
      }
      store.addListener(_onPrefsChanged);
      setState(() {
        _session = session;
        _store = store;
        language = next;
        translation = nextLabels;
        _openTruecallerOnLaunch = false;
        _showTrialAfterSignIn = showTrialAfterSignIn;
        _loginMessage = null;
      });
      _sessionTimer?.cancel();
      _sessionTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => unawaited(_checkSession()),
      );
      _scheduleExpiry(session);
    } catch (_) {
      await store.close();
      rethrow;
    }
  }

  Future<void> _checkSession() async {
    final session = _session;
    if (session == null || _checkingSession || _signingOut) return;
    const expired = PilotProblem('sign_in_required');
    if (!session.expires.isAfter(DateTime.now())) {
      await _endSession(session, expired);
      return;
    }
    _checkingSession = true;
    try {
      final fresh = await auth.check(session.token);
      if (!mounted || _session != session || _signingOut) return;
      if (fresh.account != session.account) {
        await _endSession(session, expired);
      } else if (fresh.expires != session.expires) {
        await auth.save(fresh);
        if (!mounted || _session != session || _signingOut) return;
        _session = fresh;
        _scheduleExpiry(fresh);
      }
    } on PilotProblem catch (problem) {
      if (!mounted || _session != session || _signingOut) return;
      if (!session.expires.isAfter(DateTime.now())) {
        await _endSession(session, expired);
      } else if (!problem.canUseOffline) {
        await _endSession(session, problem);
      }
    } on PlatformException {
      // A failed cache write leaves the previous verified expiry in effect.
    } finally {
      _checkingSession = false;
    }
  }

  void _scheduleExpiry(PilotSession session) {
    _expiryTimer?.cancel();
    _expiryTimer = Timer(session.expires.difference(DateTime.now()), () {
      if (!mounted || _session != session) return;
      if (session.expires.isAfter(DateTime.now())) {
        _scheduleExpiry(session);
        return;
      }
      unawaited(_endSession(session, const PilotProblem('sign_in_required')));
    });
  }

  Future<void> _clearSavedSession() async {
    try {
      await auth.clear();
    } on PlatformException {
      debugPrint('$appName could not clear its saved session.');
    }
  }

  Future<void> _endSession(PilotSession session, PilotProblem problem) async {
    if (!mounted || _session != session) return;
    final clearing = _clearSavedSession();
    _detach(problem.message);
    await clearing;
  }

  void _detach(String? message) {
    final store = _store;
    _sessionTimer?.cancel();
    _expiryTimer?.cancel();
    store?.removeListener(_onPrefsChanged);
    setState(() {
      _session = null;
      _store = null;
      _loginMessage = message;
    });
    if (store != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(store.close()),
      );
    }
  }

  Future<void> _signOut() async {
    final session = _session;
    if (session == null || _signingOut) return;
    _signingOut = true;
    try {
      await auth.clear();
    } finally {
      _signingOut = false;
    }
    if (mounted && _session == session) _detach(null);
    try {
      await auth.revoke(session);
    } on PilotProblem {
      // The local session has already been erased.
    }
  }

  Future<void> _onPrefsChanged() async {
    final store = _store;
    if (store == null) return;
    final next = store.preference('language', language);
    if (next == language) return;
    final nextLabels = await Labels.load(next);
    if (!mounted ||
        _store != store ||
        next != store.preference('language', language)) {
      return;
    }
    setState(() {
      language = next;
      translation = nextLabels;
    });
  }

  Future<void> _changeLanguage(String next) async {
    final nextLabels = next == 'en' ? widget.english : await Labels.load(next);
    if (!mounted || _session != null) return;
    setState(() {
      language = next;
      translation = nextLabels;
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    key: ValueKey(_session?.account ?? 'welcome'),
    debugShowCheckedModeBanner: false,
    title: appName,
    theme: bookTheme(),
    locale: Locale(language),
    supportedLocales: languages.keys.map(Locale.new),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => Labels(
      language: language,
      ids: englishIds,
      translation: translation,
      child: child!,
    ),
    home: _starting
        ? const Scaffold(body: Center(child: CircularProgressIndicator()))
        : _store == null
        ? PilotLoginPage(
            auth: auth,
            language: language,
            onLanguage: _changeLanguage,
            onSignedIn: (session) =>
                _attach(session, showTrialAfterSignIn: true),
            autoStart: _openTruecallerOnLaunch,
            message: _loginMessage,
          )
        : BookHome(
            store: _store!,
            onSignOut: _signOut,
            showTrialAfterSignIn: _showTrialAfterSignIn,
          ),
  );
}

class BookHome extends StatefulWidget {
  const BookHome({
    super.key,
    required this.store,
    required this.onSignOut,
    required this.showTrialAfterSignIn,
  });
  final BookStore store;
  final Future<void> Function() onSignOut;
  final bool showTrialAfterSignIn;
  @override
  State<BookHome> createState() => _BookHomeState();
}

class _BookHomeState extends State<BookHome> {
  int _active = 0;
  final _visitedTabs = <int>{0};
  late ({int id, String name}) _business;
  bool _trialOfferOpen = false;
  BookStore get store => widget.store;

  @override
  void initState() {
    super.initState();
    _business = _selectedBusiness();
    store.addListener(_updateBusiness);
    if (widget.showTrialAfterSignIn &&
        store.preference('trial_offer_seen', 'false') == 'false') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_showTrialOffer());
      });
    }
  }

  @override
  void didUpdateWidget(BookHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != store) {
      oldWidget.store.removeListener(_updateBusiness);
      _business = _selectedBusiness();
      store.addListener(_updateBusiness);
    }
  }

  @override
  void dispose() {
    store.removeListener(_updateBusiness);
    super.dispose();
  }

  ({int id, String name}) _selectedBusiness() {
    final business = store.selected;
    return (id: business.id, name: business.name);
  }

  void _updateBusiness() {
    final business = _selectedBusiness();
    if (_business == business) return;
    setState(() {
      if (_business.id != business.id && _active != 1) {
        _visitedTabs.remove(1);
      }
      _business = business;
    });
  }

  void _selectTab(int index) {
    if (_active == index) return;
    setState(() {
      _active = index;
      _visitedTabs.add(index);
    });
  }

  Widget _tab(int index, WidgetBuilder builder, {Key? key}) {
    if (!_visitedTabs.contains(index)) return const SizedBox.shrink();
    return _RetainedBookTab(
      key: key,
      store: store,
      selected: index == _active,
      builder: builder,
    );
  }

  Future<void> _showTrialOffer() async {
    if (_trialOfferOpen) return;
    _trialOfferOpen = true;
    try {
      final started = await TrialOfferPage.open(context);
      if (!mounted) return;
      if (started == true) _selectTab(0);
      await store.setPreference('trial_offer_seen', 'true');
    } catch (error) {
      if (mounted) notice(context, friendlyError(error));
    } finally {
      _trialOfferOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final business = _business;
    return Scaffold(
      backgroundColor: switch (_active) {
        0 => shellSurface,
        1 => const Color(0xfffafafa),
        _ => surface,
      },
      appBar: AppBar(
        title: _active == 2
            ? Padding(
                padding: const EdgeInsets.only(left: 16),
                child: Text(
                  context.tr('Settings'),
                  style: const TextStyle(fontSize: 20),
                ),
              )
            : InkWell(
                onTap: () => chooseBusiness(context, store),
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          business.name == 'Business Name'
                              ? context.tr(business.name)
                              : business.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Icon(Icons.expand_more, size: 22),
                    ],
                  ),
                ),
              ),
        actions: _active == 0
            ? [
                Center(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => exportAll(context, store),
                    child: Container(
                      height: 31,
                      padding: const EdgeInsets.symmetric(horizontal: 8.5),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.white38),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.file_download_rounded, size: 17),
                          const SizedBox(width: 6),
                          Text(
                            context.tr('Report'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: context.tr('Earn'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => const ReferralPage(),
                    ),
                  ),
                  icon: SizedBox(
                    width: 32,
                    height: 37,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Align(
                          alignment: Alignment.topCenter,
                          child: Text(
                            '🎁',
                            style: TextStyle(fontSize: 23, height: 1.1),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Transform.rotate(
                            angle: 0.15,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                context.tr('Earn'),
                                style: const TextStyle(
                                  color: ink,
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ]
            : null,
      ),
      body: IndexedStack(
        index: _active,
        children: [
          _tab(0, (_) => StaffHome(store: store)),
          _tab(
            1,
            (_) => CashbookPage(store: store),
            key: ValueKey(business.id),
          ),
          _tab(
            2,
            (context) => SettingsPage(
              store: store,
              onSignOut: () async {
                try {
                  await widget.onSignOut();
                } on PlatformException {
                  if (context.mounted) {
                    notice(context, '$appName could not sign out.');
                  }
                }
              },
              onOpenTrialOffer: _showTrialOffer,
            ),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x10000000), blurRadius: 17)],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 74,
            child: Row(
              children: [
                for (final (index, icon, label) in [
                  (0, Icons.people_rounded, 'Staff'),
                  (1, Icons.account_balance_wallet_rounded, 'Cashbook'),
                  (2, Icons.settings_rounded, 'Settings'),
                ])
                  Expanded(
                    child: Semantics(
                      selected: index == _active,
                      button: true,
                      child: InkWell(
                        onTap: () => _selectTab(index),
                        child: Padding(
                          padding: EdgeInsets.only(right: index < 2 ? 10 : 0),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  // Fade the same blue through both states to
                                  // avoid a dark flash between tabs.
                                  color: index == _active
                                      ? pale
                                      : pale.withValues(alpha: 0),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  icon,
                                  color: index == _active
                                      ? blue
                                      : const Color(0xffb8b8b8),
                                  size: 23,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                context.tr(label),
                                style: TextStyle(
                                  color: index == _active
                                      ? blue
                                      : const Color(0xffb8b8b8),
                                  fontSize: 11,
                                  fontWeight: index == _active
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RetainedBookTab extends StatefulWidget {
  const _RetainedBookTab({
    super.key,
    required this.store,
    required this.selected,
    required this.builder,
  });

  final BookStore store;
  final bool selected;
  final WidgetBuilder builder;

  @override
  State<_RetainedBookTab> createState() => _RetainedBookTabState();
}

class _RetainedBookTabState extends State<_RetainedBookTab> {
  Widget? _page;

  @override
  void initState() {
    super.initState();
    if (widget.selected) widget.store.addListener(_refresh);
  }

  @override
  void didUpdateWidget(_RetainedBookTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final storeChanged = oldWidget.store != widget.store;
    if (!storeChanged && oldWidget.selected == widget.selected) return;
    if (oldWidget.selected) oldWidget.store.removeListener(_refresh);
    if (widget.selected) widget.store.addListener(_refresh);
    if (widget.selected || storeChanged) _page = null;
  }

  @override
  void dispose() {
    if (widget.selected) widget.store.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() => setState(() => _page = null);

  @override
  Widget build(BuildContext context) => TickerMode(
    enabled: widget.selected,
    child: ExcludeFocus(
      excluding: !widget.selected,
      child: _page ??= widget.builder(context),
    ),
  );
}
