import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'ui.dart';

class TrialDemo extends StatefulWidget {
  const TrialDemo({super.key});

  @override
  State<TrialDemo> createState() => _TrialDemoState();
}

class _TrialDemoState extends State<TrialDemo> with WidgetsBindingObserver {
  int? _textureId;
  bool _loading = true;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = ModalRoute.isCurrentOf(context) ?? true;
    unawaited(_updatePlayback());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    unawaited(_updatePlayback());
  }

  Future<void> _open() async {
    try {
      final id = await NativeActions.channel.invokeMethod<int>('openTrialDemo');
      if (!mounted) {
        if (id != null) await _close(id);
        return;
      }
      setState(() {
        _textureId = id;
        _loading = false;
      });
      await _updatePlayback();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updatePlayback() async {
    final id = _textureId;
    if (id == null) return;
    final inForeground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    try {
      await NativeActions.channel.invokeMethod<void>('setTrialDemoPlaying', {
        'textureId': id,
        'playing': _visible && inForeground,
      });
    } catch (_) {
      if (!mounted || _textureId != id) return;
      setState(() => _textureId = null);
      await _close(id);
    }
  }

  Future<void> _close(int id) async {
    try {
      await NativeActions.channel.invokeMethod<void>('closeTrialDemo', {
        'textureId': id,
      });
    } catch (_) {
      // The Android engine can already be detached when the widget disposes.
    }
  }

  void _retry() {
    setState(() => _loading = true);
    unawaited(_open());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final id = _textureId;
    if (id != null) unawaited(_close(id));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = _textureId;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/trial/demo-poster.jpg',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        if (id != null) Texture(textureId: id),
        if (id == null && !_loading)
          Center(
            child: IconButton.filled(
              onPressed: _retry,
              tooltip: context.tr('Retry demo video'),
              style: IconButton.styleFrom(
                backgroundColor: Colors.black54,
                foregroundColor: Colors.white,
                fixedSize: const Size.square(56),
              ),
              icon: const Icon(Icons.replay, size: 28),
            ),
          ),
      ],
    );
  }
}
