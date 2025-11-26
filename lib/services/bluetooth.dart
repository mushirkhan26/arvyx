import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

// BLE
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb;

// Classic
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart' as fbs;

class BleDevice {
  final fb.BluetoothDevice device;
  BleDevice(this.device);
}

class ClassicDevice {
  final fbs.BluetoothDevice device;
  ClassicDevice(this.device);
}

class BluetoothService {
  // ---------------------------
  //        BLE Section
  // ---------------------------

  // StreamSubscription now matches the latest API
  StreamSubscription<List<fb.ScanResult>>? _bleScanSub;

  /// Start BLE scan
  Stream<fb.ScanResult> scanBle({Duration timeout = const Duration(seconds: 5)}) {
    final controller = StreamController<fb.ScanResult>();

    // Start scan (static API)
    fb.FlutterBluePlus.startScan(timeout: timeout);

    // Listen for results (scanResults is a Stream<List<ScanResult>>)
    _bleScanSub = fb.FlutterBluePlus.scanResults.listen(
          (results) {
        for (var r in results) {
          controller.add(r);
        }
      },
      onError: controller.addError,
      onDone: controller.close,
    );

    return controller.stream;
  }

  /// Stop BLE scan
  Future<void> stopBleScan() async {
    await fb.FlutterBluePlus.stopScan(); // static API
    await _bleScanSub?.cancel();
    _bleScanSub = null;
  }

  /// Connect BLE Device
  /// NOTE: flutter_blue_plus requires a License enum to connect.
  ///       License values are not publicly documented.
  ///       Uncomment and provide a valid License value if you have it.
  /*
  Future<void> bleConnect(fb.BluetoothDevice device) async {
    try {
      await device.connect(
        timeout: const Duration(seconds: 8),
        autoConnect: false,
        license: fb.License.<YOUR_VALUE>, // Replace <YOUR_VALUE> with valid enum
      );
    } catch (e) {
      print("BLE Connect Error: $e");
    }
  }
  */

  /// Disconnect BLE Device
  Future<void> bleDisconnect(fb.BluetoothDevice device) async {
    try {
      await device.disconnect();
    } catch (_) {}
  }

  /// Discover BLE Services
  Future<List<fb.BluetoothService>> discoverServices(fb.BluetoothDevice device) async {
    return await device.discoverServices();
  }

  /// Write to BLE Characteristic
  Future<void> bleWriteCharacteristic(
      fb.BluetoothDevice device,
      fb.Guid serviceId,
      fb.Guid charId,
      List<int> data,
      ) async {
    final services = await device.discoverServices();
    final svc = services.firstWhere(
          (s) => s.uuid == serviceId,
      orElse: () => throw "Service not found",
    );
    final char = svc.characteristics.firstWhere(
          (c) => c.uuid == charId,
      orElse: () => throw "Characteristic not found",
    );
    await char.write(data, withoutResponse: false);
  }

  /// Listen to BLE notifications
  Stream<List<int>> bleListenToNotifications(
      fb.BluetoothDevice device,
      fb.Guid serviceId,
      fb.Guid charId,
      ) async* {
    final services = await device.discoverServices();
    final svc = services.firstWhere((s) => s.uuid == serviceId);
    final char = svc.characteristics.firstWhere((c) => c.uuid == charId);

    await char.setNotifyValue(true);
    yield* char.value;
  }

  // ---------------------------
  //    Classic Bluetooth Section
  // ---------------------------
  final fbs.FlutterBluetoothSerial _classic = fbs.FlutterBluetoothSerial.instance;
  StreamSubscription<fbs.BluetoothDiscoveryResult>? _classicScanSub;

  /// Start Classic Bluetooth discovery
  Stream<fbs.BluetoothDiscoveryResult> scanClassic() {
    final controller = StreamController<fbs.BluetoothDiscoveryResult>();

    _classicScanSub = _classic.startDiscovery().listen(
          (r) => controller.add(r),
      onError: controller.addError,
      onDone: controller.close,
    );

    return controller.stream;
  }

  /// Stop Classic Bluetooth discovery
  Future<void> stopClassicScan() async {
    await _classic.cancelDiscovery();
    await _classicScanSub?.cancel();
    _classicScanSub = null;
  }

  /// Connect to Classic Bluetooth (SPP)
  Future<fbs.BluetoothConnection> classicConnect(String address) {
    return fbs.BluetoothConnection.toAddress(address);
  }

  /// Write to Classic Bluetooth device
  Future<void> classicWrite(fbs.BluetoothConnection conn, String text) async {
    if (conn.isConnected) {
      conn.output.add(Uint8List.fromList(utf8.encode(text)));
      await conn.output.allSent;
    }
  }

  // ---------------------------
  // Cleanup
  // ---------------------------
  void dispose() {
    _bleScanSub?.cancel();
    _classicScanSub?.cancel();
  }
}
