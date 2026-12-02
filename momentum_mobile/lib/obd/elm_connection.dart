import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
/// Classic Bluetooth SPP link to an ELM327 adapter (common for USB-style ELM327 clones).
class ElmConnection {
  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _subscription;
  Timer? _keepAlive;
  String _partial = '';
  Completer<void>? _prompt;
  int _promptGen = 0;
  final StreamController<String> _lineController =
      StreamController<String>.broadcast();

  /// Called when the RFCOMM link drops (dongle sleep, out of range, ignition off, etc.).
  void Function()? onDisconnected;

  Stream<String> get lines => _lineController.stream;

  bool get isConnected => _connection?.isConnected ?? false;

  Future<void> _safeDisconnectFromSocketEvent() async {
    try {
      await disconnect();
    } catch (_) {
      // Ignore teardown errors from remote socket closure.
    }
  }

  void _signalPrompt() {
    final pending = _prompt;
    _prompt = null;
    if (pending != null && !pending.isCompleted) pending.complete();
  }

  void _emitLine(String line) {
    if (line.isEmpty) return;
    if (!_lineController.isClosed) _lineController.add(line);
  }

  void _onData(Uint8List data) {
    _partial += ascii.decode(data, allowInvalid: true);
    while (true) {
      final cr = _partial.indexOf('\r');
      final prompt = _partial.indexOf('>');
      if (cr < 0 && prompt < 0) break;
      final takePrompt = prompt >= 0 && (cr < 0 || prompt < cr);
      final i = takePrompt ? prompt : cr;
      final line = _partial.substring(0, i).trim();
      _partial = _partial.substring(i + 1);
      if (takePrompt) _signalPrompt();
      _emitLine(line);
    }
  }

  Future<void> connect(
    String address, {
    int attempts = 3,
    Duration? attemptTimeout,
  }) async {
    await disconnect(notifyListeners: false);
    Object? lastError;
    for (var attempt = 1; attempt <= attempts; attempt++) {
      try {
        _connection = await BluetoothConnection.toAddress(address).timeout(
          attemptTimeout ?? Duration(seconds: 18 + (attempt * 6)),
        );
        lastError = null;
        break;
      } catch (e) {
        lastError = e;
        _connection = null;
        if (attempt < attempts) {
          await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
        }
      }
    }
    if (_connection == null || !isConnected) {
      throw lastError ?? TimeoutException('Could not open Bluetooth socket');
    }
    _subscription = _connection!.input!.listen(
      _onData,
      onError: (_) {
        unawaited(_safeDisconnectFromSocketEvent());
      },
      onDone: () {
        unawaited(_safeDisconnectFromSocketEvent());
      },
      cancelOnError: true,
    );
  }

  Future<void> writeRaw(String s) async {
    final c = _connection;
    if (c == null || !c.isConnected) {
      throw StateError('Not connected to OBD adapter');
    }
    c.output.add(Uint8List.fromList(ascii.encode(s)));
    await c.output.allSent;
  }

  /// Sends one ELM327 command (CR terminator added).
  Future<void> writeCommand(String command) => writeRaw('$command\r');

  /// Sends a command and waits until the adapter prints `>`, so the next
  /// command cannot collide with a reply still on the wire.
  Future<void> writeCommandAndWait(
    String command, {
    Duration timeout = const Duration(milliseconds: 1600),
  }) async {
    final gen = ++_promptGen;
    final done = Completer<void>();
    _prompt = done;
    try {
      await writeCommand(command);
      await done.future.timeout(timeout);
    } on TimeoutException {
      if (_promptGen == gen && identical(_prompt, done)) {
        _prompt = null;
      }
      await _resyncPrompt();
    } catch (e) {
      if (_promptGen == gen && identical(_prompt, done)) {
        _prompt = null;
      }
      rethrow;
    }
  }

  Future<void> _resyncPrompt() async {
    if (!isConnected) return;
    final gen = ++_promptGen;
    final done = Completer<void>();
    _prompt = done;
    try {
      await writeRaw('\r');
      await done.future.timeout(const Duration(milliseconds: 500));
    } catch (_) {
      if (_promptGen == gen && identical(_prompt, done)) {
        _prompt = null;
      }
    }
  }

  /// Cheap ELM clones drop RFCOMM if the bus goes quiet. ATRV is a no-op read.
  void startKeepAlive({Duration interval = const Duration(seconds: 12)}) {
    stopKeepAlive();
    _keepAlive = Timer.periodic(interval, (_) async {
      if (!isConnected) return;
      try {
        await writeCommand('ATRV');
      } catch (_) {
        // Poll loop or a closing socket — ignore; onDone handles teardown.
      }
    });
  }

  void stopKeepAlive() {
    _keepAlive?.cancel();
    _keepAlive = null;
  }

  /// [notifyListeners] false when the app user chose to disconnect (no "lost link" toast).
  Future<void> disconnect({bool notifyListeners = true}) async {
    final wasConnected = isConnected;
    stopKeepAlive();
    try {
      await _subscription?.cancel();
    } catch (_) {}
    _subscription = null;
    try {
      await _connection?.close();
    } catch (_) {}
    _connection = null;
    _partial = '';
    _signalPrompt();
    if (wasConnected && notifyListeners) {
      onDisconnected?.call();
    }
  }

  Future<void> dispose() async {
    await disconnect(notifyListeners: false);
    if (!_lineController.isClosed) {
      await _lineController.close();
    }
  }
}
