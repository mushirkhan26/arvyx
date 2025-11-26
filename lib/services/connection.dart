import 'dart:async';

enum ConnState {
  disconnected,
  scanning,
  connecting,
  connected,
  error,
  reconnecting,
}

class ConnectionWrapper {
  ConnState _state = ConnState.disconnected;
  final StreamController<ConnState> _stateCtrl = StreamController.broadcast();
  ConnState get state => _state;
  Stream<ConnState> get stateStream => _stateCtrl.stream;

  final Duration retryDelay;
  final int maxRetries;
  int _retryCount = 0;
  Timer? _timeoutTimer;

  ConnectionWrapper({this.retryDelay = const Duration(seconds: 3), this.maxRetries = 5});

  void _setState(ConnState s) {
    _state = s;
    _stateCtrl.add(s);
  }

  void startScanning() => _setState(ConnState.scanning);
  void startConnecting() {
    _retryCount = 0;
    _setState(ConnState.connecting);
    _startTimeout();
  }

  void connected() {
    _cancelTimeout();
    _retryCount = 0;
    _setState(ConnState.connected);
  }

  void disconnected({bool shouldReconnect = true}) {
    _cancelTimeout();
    _setState(ConnState.disconnected);
    if (shouldReconnect) _scheduleReconnect();
  }

  void error() {
    _cancelTimeout();
    _setState(ConnState.error);
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_retryCount >= maxRetries) {
      // stop trying
      return;
    }
    _retryCount++;
    _setState(ConnState.reconnecting);
    Future.delayed(retryDelay, () {
      // user of wrapper should call connect() when state becomes reconnecting
      _setState(ConnState.connecting);
      _startTimeout();
    });
  }

  void _startTimeout([Duration d = const Duration(seconds: 8)]) {
    _cancelTimeout();
    _timeoutTimer = Timer(d, () {
      // timeout occurred
      _setState(ConnState.error);
      _scheduleReconnect();
    });
  }

  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  void dispose() {
    _cancelTimeout();
    _stateCtrl.close();
  }
}
