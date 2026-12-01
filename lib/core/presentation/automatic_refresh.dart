import 'dart:async';

import 'package:material_ui/material_ui.dart';

mixin AutomaticRefresh<T extends StatefulWidget> on State<T> {
  Timer? _refreshTimer;
  late final AppLifecycleListener _lifecycle;
  bool _refreshing = false;
  bool _hadRoute = false;
  bool _wasCurrent = false;
  int refreshGeneration = 0;

  bool get automaticRefreshAvailable => true;
  bool get automaticRefreshEnabled => true;
  bool get automaticRefreshVisible =>
      mounted &&
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
      ModalRoute.of(context)?.isCurrent == true;

  Future<void> refreshAutomatically();
  void automaticRefreshFailed(Object failure) {}

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed) {
          _startTimer();
          _check();
        } else {
          _stopTimer();
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final current = ModalRoute.of(context)?.isCurrent == true;
    if (current) {
      _startTimer();
      if (_hadRoute && !_wasCurrent) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _check());
      }
    } else {
      _stopTimer();
    }
    _hadRoute = true;
    _wasCurrent = current;
  }

  void _startTimer() {
    if (!automaticRefreshAvailable || !automaticRefreshVisible) return;
    _refreshTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => _check(),
    );
  }

  @override
  void didUpdateWidget(covariant T oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startTimer();
  }

  void _stopTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    refreshGeneration++;
  }

  Future<void> _check() async {
    if (!automaticRefreshAvailable ||
        !automaticRefreshEnabled ||
        !automaticRefreshVisible ||
        (MediaQuery.maybeOf(context)?.viewInsets.bottom ?? 0) > 0 ||
        _refreshing) {
      return;
    }
    _refreshing = true;
    final generation = refreshGeneration;
    try {
      await refreshAutomatically();
    } on Object catch (failure) {
      if (automaticRefreshVisible && generation == refreshGeneration) {
        automaticRefreshFailed(failure);
      }
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _stopTimer();
    _lifecycle.dispose();
    super.dispose();
  }
}
