import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qash_mobile/app/printer/bluetooth_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a paused station never tries to reconnect (no toast spam)', () async {
    SharedPreferences.setMockInitialValues({
      'printer.lastDeviceAddress': 'AA:BB:CC:DD:EE:FF',
      'printer.lastDeviceName': 'RPP02N',
      'printer.reconnectPaused': true,
    });
    final printer = BluetoothPrinterService();
    final states = <PrinterConnectionState>[];
    printer.connectionState.listen(states.add);

    expect(await printer.reconnectToLastKnown(), isFalse);
    await Future<void>.delayed(Duration.zero);

    expect(printer.reconnectPaused, isTrue);
    expect(states, isEmpty, reason: 'connect() was never called');
  });

  test('without the pause the remembered printer is retried', () async {
    SharedPreferences.setMockInitialValues({'printer.lastDeviceAddress': 'AA:BB:CC:DD:EE:FF'});
    final printer = BluetoothPrinterService();
    final states = <PrinterConnectionState>[];
    printer.connectionState.listen(states.add);

    await printer.reconnectToLastKnown(); // no native side in tests: the attempt fails
    await Future<void>.delayed(Duration.zero);

    expect(states.first, PrinterConnectionState.connecting);
  });
}
