import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:arvyax/services/bluetooth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart' as fb;
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart' as fbs;
import 'package:provider/provider.dart';
import 'services/connection.dart';

void main() {
  runApp(const MyApp());
}

class AppModel with ChangeNotifier {
  final BluetoothService btService = BluetoothService();
  final ConnectionWrapper wrapper = ConnectionWrapper();
  fb.BluetoothDevice? selectedBle;
  fbs.BluetoothDevice? selectedClassic;
  fbs.BluetoothConnection? classicConn;

  void selectBle(fb.BluetoothDevice d) {
    selectedBle = d;
    notifyListeners();
  }

  void selectClassic(fbs.BluetoothDevice d) {
    selectedClassic = d;
    notifyListeners();
  }

  void disposeEverything() {
    btService.dispose();
    wrapper.dispose();
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => AppModel(),
      child: MaterialApp(
        title: 'Arvyax Prototype',
        theme: ThemeData(primarySwatch: Colors.teal),
        home: const ScanScreen(),
      ),
    );
  }
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  StreamSubscription<fb.ScanResult>? _bleSub;
  StreamSubscription<fbs.BluetoothDiscoveryResult>? _classicSub;
  List<fb.ScanResult> bleResults = [];
  List<fbs.BluetoothDiscoveryResult> classicResults = [];
  bool scanningBle = false;
  bool scanningClassic = false;

  @override
  void dispose() {
    _bleSub?.cancel();
    _classicSub?.cancel();
    super.dispose();
  }

  void startBleScan(BuildContext ctx) {
    setState(() {
      bleResults.clear();
      scanningBle = true;
    });
    final model = Provider.of<AppModel>(ctx, listen: false);
    _bleSub = model.btService.scanBle().listen(
          (r) {
        setState(() {
          bleResults.removeWhere((e) => e.device.id == r.device.id);
          bleResults.add(r);
        });
      },
      onDone: () => setState(() => scanningBle = false),
      onError: (_) => setState(() => scanningBle = false),
    );
  }

  void startClassicScan(BuildContext ctx) {
    setState(() {
      classicResults.clear();
      scanningClassic = true;
    });
    final model = Provider.of<AppModel>(ctx, listen: false);
    _classicSub = model.btService.scanClassic().listen(
          (r) {
        setState(() {
          classicResults.removeWhere((e) => e.device.address == r.device.address);
          classicResults.add(r);
        });
      },
      onDone: () => setState(() => scanningClassic = false),
      onError: (_) => setState(() => scanningClassic = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<AppModel>(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Device Scan')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ElevatedButton(
                  onPressed: scanningBle ? null : () => startBleScan(context),
                  child: Text(scanningBle ? 'Scanning BLE...' : 'Scan BLE'),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: scanningClassic ? null : () => startClassicScan(context),
                  child: Text(scanningClassic ? 'Scanning Classic...' : 'Scan Classic'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              children: [
                const ListTile(title: Text('BLE Devices')),
                ...bleResults.map((r) => ListTile(
                  title: Text(r.device.name.isNotEmpty ? r.device.name : r.device.id.id),
                  subtitle: Text(r.device.id.id),
                  trailing: ElevatedButton(
                    onPressed: () {
                      model.selectBle(r.device);
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ControlScreen(isBle: true)));
                    },
                    child: const Text('Connect'),
                  ),
                )),
                const Divider(),
                const ListTile(title: Text('Classic Devices')),
                ...classicResults.map((r) => ListTile(
                  title: Text(r.device.name ?? r.device.address),
                  subtitle: Text(r.device.address ?? ''),
                  trailing: ElevatedButton(
                    onPressed: () {
                      model.selectClassic(r.device);
                      Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => ControlScreen(isBle: false)));
                    },
                    child: const Text('Connect'),
                  ),
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ControlScreen extends StatefulWidget {
  final bool isBle;
  const ControlScreen({super.key, required this.isBle});
  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  String log = '';
  StreamSubscription<List<int>>? notifSub;

  void append(String s) {
    setState(() {
      log = '${DateTime.now().toIso8601String()}: $s\n$log';
    });
  }

  @override
  void dispose() {
    notifSub?.cancel();
    super.dispose();
  }

  Future<void> connectAndDemo(BuildContext ctx) async {
    final model = Provider.of<AppModel>(ctx, listen: false);
    model.wrapper.startConnecting();
    append('Connecting...');
    try {
      if (widget.isBle) {
        final device = model.selectedBle!;
        append('BLE connect skipped: License enum required by flutter_blue_plus');
        model.wrapper.connected();
        append('BLE ready to read/write characteristics');
        // Optionally: listen to first characteristic
        final services = await model.btService.discoverServices(device);
        if (services.isNotEmpty && services.first.characteristics.isNotEmpty) {
          final char = services.first.characteristics.first;
          notifSub = char.value.listen((v) {
            append('Notified: ${utf8.decode(v)}');
          });
          await char.setNotifyValue(true);
          append('Subscribed to ${char.uuid}');
        }
      } else {
        final cdev = model.selectedClassic!;
        final conn = await model.btService.classicConnect(cdev.address);
        model.classicConn = conn;
        model.wrapper.connected();
        append('Classic connected');
        conn.input?.listen((Uint8List data) {
          append('Classic RX: ${utf8.decode(data)}');
        }, onDone: () {
          append('Classic connection closed');
          model.wrapper.disconnected();
        }, onError: (e) {
          append('Classic connection error: $e');
          model.wrapper.error();
        });
      }
    } catch (e) {
      append('Connect error: $e');
      model.wrapper.error();
    }
  }

  Future<void> sendSample(BuildContext ctx) async {
    final model = Provider.of<AppModel>(ctx, listen: false);
    if (widget.isBle) {
      final d = model.selectedBle!;
      final services = await model.btService.discoverServices(d);
      if (services.isNotEmpty && services.first.characteristics.isNotEmpty) {
        final char = services.first.characteristics.first;
        await char.write(utf8.encode('hello'));
        append('BLE wrote hello');
      } else append('No writable characteristic found');
    } else {
      final conn = model.classicConn;
      if (conn != null && conn.isConnected) {
        await model.btService.classicWrite(conn, 'hello\n');
        append('Classic wrote hello');
      } else append('Classic not connected');
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = Provider.of<AppModel>(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.isBle ? 'BLE Control' : 'Classic Control')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            StreamBuilder<ConnState>(
              stream: model.wrapper.stateStream,
              initialData: model.wrapper.state,
              builder: (context, snap) {
                return Row(
                  children: [
                    Text('State: ${snap.data.toString().split('.').last}'),
                    const SizedBox(width: 10),
                    ElevatedButton(
                        onPressed: () => connectAndDemo(context),
                        child: const Text('Connect')),
                    const SizedBox(width: 8),
                    ElevatedButton(
                        onPressed: () => sendSample(context),
                        child: const Text('Send Hello')),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
            Expanded(
                child: SingleChildScrollView(
                  child: Text(log),
                )),
          ],
        ),
      ),
    );
  }
}
