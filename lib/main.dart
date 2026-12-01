// main.dart  —  headless polling print station
//
// First launch: shows SetupScreen asking for server URL + activation token.
// After activation, DeviceConfig is saved to SharedPreferences and the
// station screen starts automatically on every subsequent launch.

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;
import 'app/net.dart';
import 'app/theme.dart';
import 'app/config/config_service.dart';
import 'app/config/device_config.dart';
import 'app/config/setup_screen.dart';
import 'app/printer/bluetooth_service.dart';
import 'app/printer/print_queue.dart';
import 'app/printer/poll_service.dart';
import 'app/printer/reverb_service.dart';
import 'app/printer/print_notifications.dart';
import 'app/printer/printing_overlay.dart';
import 'app/printer/failed_jobs_screen.dart';
import 'app/station_native.dart';
import 'app/permissions/permissions.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PrintNotifications.init();
  runApp(const PrintStationApp());
}

class PrintStationApp extends StatelessWidget {
  const PrintStationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Qash Mobile',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const _Launcher(),
    );
  }
}

/// Loads config from SharedPreferences; shows SetupScreen if not yet activated.
class _Launcher extends StatefulWidget {
  const _Launcher();

  @override
  State<_Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<_Launcher> {
  DeviceConfig? _config;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final config = await ConfigService.load();
    setState(() {
      _config = config;
      _loading = false;
    });
  }

  void _onActivated(DeviceConfig config) {
    setState(() => _config = config);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_config == null) {
      return SetupScreen(onActivated: _onActivated);
    }
    return StationScreen(config: _config!);
  }
}

class StationScreen extends StatefulWidget {
  final DeviceConfig config;

  const StationScreen({super.key, required this.config});

  @override
  State<StationScreen> createState() => _StationScreenState();
}

class _StationScreenState extends State<StationScreen> with WidgetsBindingObserver {
  late final BluetoothPrinterService _printerService;
  late final PrintQueue _printQueue;
  late final PollService _pollService;
  late final ReverbService _reverbService;

  String _printerStatus = 'Memulai…';
  String _pollStatus = 'Memulai…';
  String _pushStatus = 'Memulai…';
  int _navIndex = 0;
  int _failedCount = 0;

  PrintingOverlayState _overlayState = PrintingOverlayState.hidden;
  final _overlayTracker = PrintingOverlayTracker();
  Timer? _overlayHideTimer;
  Timer? _reconnectTimer;
  StreamSubscription<void>? _unauthorizedSub;

  /// Server rejected our token (revoked, or re-activated on another phone).
  bool _revoked = false;

  /// Bluetooth permission refused; retried when the cashier returns from Settings.
  bool _permissionDenied = false;
  bool _started = false;

  /// Bluetooth scan and connect in flight; some Android devices take many
  /// seconds, so the buttons show progress instead of looking frozen.
  bool _searching = false;

  /// The red stop button was pressed during a scan or connect.
  bool _stopRequested = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.config;
    _printerService = BluetoothPrinterService();
    _printQueue = PrintQueue(printerService: _printerService);
    _pollService = PollService(
      printQueue: _printQueue,
      apiBaseUrl: cfg.apiBaseUrl,
      stationId: cfg.stationId,
      authToken: cfg.apiToken,
    );
    _reverbService = ReverbService(
      // The socket only says "go fetch"; jobs always come from the poll.
      onSubscription: _pollService.onPushSubscription,
      onJobsWaiting: _pollService.onJobsWaiting,
      apiBaseUrl: cfg.apiBaseUrl,
      tenantId: cfg.tenantId,
      outletId: cfg.outletId,
      stationId: cfg.stationId,
      apiToken: cfg.apiToken,
      appKey: cfg.reverbAppKey,
      reverbHost: cfg.reverbHost,
      reverbPort: cfg.reverbPort,
      secure: cfg.reverbSecure,
    );

    _printerService.connectionState.listen((s) {
      setState(() => _printerStatus = switch (s) {
            PrinterConnectionState.connected =>
              'Terhubung: ${_printerService.connectedDevice?.name ?? 'printer'}',
            PrinterConnectionState.connecting => 'Menghubungkan…',
            PrinterConnectionState.disconnected => _printerService.reconnectPaused ? 'Diputus' : 'Tidak terhubung',
            PrinterConnectionState.error => 'Gagal terhubung',
          });
    });
    // Printer dropped (powered off, out of range): retry the last-known
    // device every 30s so the cashier doesn't have to notice and tap.
    _reconnectTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      // `error` too: a failed reconnect leaves that state, and skipping it meant
      // a printer back in range was never picked up again.
      final s = _printerService.currentState;
      if (s == PrinterConnectionState.disconnected || s == PrinterConnectionState.error) {
        _printerService.reconnectToLastKnown();
      }
    });
    _pollService.status.listen((s) {
      setState(() => _pollStatus = s);
    });
    _reverbService.status.listen((s) {
      setState(() => _pushStatus = s);
    });
    _printQueue.jobUpdates.listen(_onJobUpdate);
    _unauthorizedSub = deviceUnauthorized.stream.listen((_) {
      if (_revoked || !mounted) return;
      _pollService.stop();
      _reverbService.dispose();
      setState(() => _revoked = true);
    });
    WidgetsBinding.instance.addObserver(this);

    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final perm = await BluetoothPermissions.ensureGranted();
    if (!mounted) return;
    setState(() => _permissionDenied = !perm.granted);
    if (!perm.granted) {
      setState(() => _printerStatus = perm.reason ?? 'Izin Bluetooth ditolak');
      return;
    }

    if (_started) return; // two quick resumes can both re-run bootstrap
    _started = true;
    await _printQueue.pruneCompleted();
    _refreshFailedCount();
    // After Bluetooth, so first launch doesn't stack prompts before setup.
    await PrintNotifications.requestPermission();
    await BluetoothPermissions.askBatteryExemptionOnce();

    // Keep the screen on and hold a foreground service so polling survives
    // the cashier switching apps or the screen timing out.
    StationNative.start('${widget.config.stationId} · ${widget.config.tenantId}');

    // Start network services immediately — don't block on Bluetooth.
    _pollService.start();
    _reverbService.start();

    await _printerService.loadPaperOverride();

    // Bluetooth reconnect runs in parallel; UI updates via connectionState stream.
    _printerService.reconnectToLastKnown().then((reconnected) {
      if (!reconnected && mounted) {
        setState(() => _printerStatus = _printerService.reconnectPaused ? 'Diputus' : 'Belum ada printer');
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from system Settings: services never started, so start them now.
    if (state != AppLifecycleState.resumed || !_permissionDenied) return;
    BluetoothPermissions.isGranted().then((ok) {
      if (ok && _permissionDenied) _bootstrap();
    });
  }

  void _onJobUpdate(PrintJob job) {
    // A server job may carry a new slip width: refresh the paper row.
    if (mounted) setState(() {});
    // In the foreground the overlay already says it; notify only when the
    // cashier is in another app.
    if (job.status == PrintJobStatus.success &&
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      PrintNotifications.notifyPrinted(job.id);
    }
    if (job.status == PrintJobStatus.failed || job.status == PrintJobStatus.success) {
      _refreshFailedCount();
    }

    final next = _overlayTracker.onJob(job.id, job.status);
    if (next != _overlayState) setState(() => _overlayState = next);

    _overlayHideTimer?.cancel();
    if (next == PrintingOverlayState.success) {
      _overlayHideTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _overlayState = PrintingOverlayState.hidden);
      });
    }
  }

  Future<void> _refreshFailedCount() async {
    final n = (await _printQueue.failedJobs()).length;
    if (mounted && n != _failedCount) setState(() => _failedCount = n);
  }

  /// Local slip, no server job id: proves the printer link without touching
  /// the backend. Laid out for the printer's paper (58mm when unknown, which
  /// also fits the narrow RPP02N).
  Future<void> _testPrint() async {
    final cfg = widget.config;
    await _printQueue.enqueue({
      '_jobType': 'test_print',
      'template': {'paperWidth': _printerService.paperWidth ?? '58'},
      'header': {'outletName': cfg.tenantId},
      'station': cfg.stationId,
      'printer': _printerService.connectedDevice?.name,
      'printedAt': DateTime.now().toString().substring(0, 16),
    });
  }

  String _paperText() {
    final width = _printerService.paperWidth;
    final how = _printerService.paperOverride == null ? 'otomatis' : 'diatur manual';
    return width == null ? 'Belum diketahui, ketuk untuk memilih' : '$width mm ($how)';
  }

  /// The printer's paper vs what the slips are laid out for.
  String? _paperMismatch() {
    final printer = _printerService.paperWidth;
    final slip = _printQueue.lastSlipPaper;
    if (printer == null || slip == null || printer == slip) return null;
    return 'Tidak cocok: struk diatur $slip mm, printer $printer mm. '
        'Periksa ukuran kertas di pengaturan printer Qash.';
  }

  Future<void> _pickPaper() async {
    final current = _printerService.paperOverride ?? 'auto';
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                child: Text('Lebar kertas printer', style: theme.textTheme.titleLarge),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  'Struk diatur sesuai lebar kertas ini.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
              for (final (value, label, hint) in [
                ('auto', 'Otomatis', 'Dibaca dari nama printer'),
                ('58', '58 mm', 'Printer kecil, portabel'),
                ('80', '80 mm', 'Printer kasir standar'),
              ])
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
                  title: Text(label, style: theme.textTheme.titleMedium),
                  subtitle: Text(hint),
                  trailing: value == current
                      ? Icon(Icons.check_circle_rounded, color: theme.colorScheme.primary)
                      : Icon(Icons.circle_outlined, color: theme.colorScheme.outline),
                  onTap: () => Navigator.pop(ctx, value),
                ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
    if (choice == null) return;
    await _printerService.setPaperOverride(choice == 'auto' ? null : choice);
    if (mounted) setState(() {});
  }

  Future<void> _pickPrinter() async {
    if (_searching) return;
    _stopRequested = false;
    setState(() {
      _searching = true;
      _printerStatus = 'Mencari printer…';
    });
    try {
      final devices = await _printerService.scan();
      if (!mounted || _stopRequested) return;
      if (devices.isEmpty) {
        setState(() => _printerStatus = 'Printer tidak ditemukan');
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Printer tidak ditemukan. Nyalakan printer dan pasangkan di pengaturan Bluetooth HP.'),
        ));
        return;
      }
      final chosen = await showModalBottomSheet<PrinterDeviceInfo>(
        context: context,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('Pilih printer', style: Theme.of(ctx).textTheme.titleLarge),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 16),
                  children: [
                    for (final d in devices)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 2),
                        leading: const Icon(Icons.print_rounded),
                        title: Text(d.name),
                        subtitle: Text(d.address),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.pop(ctx, d),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      if (!mounted) return;
      if (chosen == null) {
        setState(() => _printerStatus = _printerService.currentState == PrinterConnectionState.connected
            ? 'Terhubung: ${_printerService.connectedDevice?.name ?? 'printer'}'
            : 'Belum ada printer');
        return;
      }
      try {
        await _printerService.connect(chosen);
      } catch (e) {
        if (!mounted || _stopRequested) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal terhubung ke ${chosen.name}. Pastikan printer menyala.')),
        );
      }
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  /// Red button: stop scanning, drop the printer, and stop retrying it (each
  /// failed retry makes Android show a "Cannot establish Bluetooth" toast).
  Future<void> _stopPrinter() async {
    _stopRequested = true;
    await _printerService.stopAndDisconnect();
    if (!mounted) return;
    setState(() {
      _searching = false;
      _printerStatus = 'Diputus';
    });
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('Printer diputus. Struk tidak dicetak sampai printer dihubungkan lagi.'),
    ));
  }

  Future<void> _resetDevice({bool confirm = true}) async {
    if (confirm) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Reset perangkat?'),
          content: const Text(
              'Station ini akan berhenti mencetak sampai diaktifkan lagi dengan '
              'kode baru dari "Pasangkan ulang" di halaman Print Stations.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset')),
          ],
        ),
      );
      if (ok != true) return;
    }
    // Old jobs belong to the old station token; don't replay them under a new one.
    await _printQueue.clear();
    await ConfigService.clear();
    await StationNative.stop();
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute<void>(builder: (_) => const _Launcher()),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _unauthorizedSub?.cancel();
    _overlayHideTimer?.cancel();
    _reconnectTimer?.cancel();
    _reverbService.dispose();
    _pollService.dispose();
    _printQueue.dispose();
    _printerService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_revoked) return _buildRevoked(context);
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _navIndex,
            children: [
              _buildStationTab(context),
              FailedJobsScreen(printQueue: _printQueue),
              // Dashboard tab hidden: the backend dropped /api/dashboard/stats for
              // device tokens (audit S04-01). lib/app/dashboard/ is kept for its return.
            ],
          ),
          Positioned.fill(child: PrintingOverlay(state: _overlayState)),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: _navIndex,
          onDestinationSelected: (i) => setState(() => _navIndex = i),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.print_outlined),
              selectedIcon: Icon(Icons.print_rounded),
              label: 'Printer',
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _failedCount > 0,
                label: Text('$_failedCount'),
                child: const Icon(Icons.receipt_long_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: _failedCount > 0,
                label: Text('$_failedCount'),
                child: const Icon(Icons.receipt_long_rounded),
              ),
              label: 'Gagal',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRevoked(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: _StatusIcon(
                      icon: Icons.link_off_rounded,
                      color: scheme.error,
                      background: scheme.errorContainer,
                      size: 88,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text('Perangkat dinonaktifkan', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text(
                    'Server menolak token station ini. Mungkin dicabut di backoffice, atau sudah '
                    'dipasangkan di HP lain. Minta kode baru lewat "Pasangkan ulang" di halaman '
                    'Print Stations.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: () => _resetDevice(confirm: false),
                    child: const Text('Pasangkan ulang'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// One answer to "is printing working?", from the printer link and the poll
  /// loop. Real-time is left out: it only wakes the poll early, and printing
  /// carries on without it.
  _Health _health(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppTheme.status(context);
    final printer = _printerService.currentState;
    final serverDown = _pollStatus.startsWith('Offline') || _pollStatus.startsWith('Perangkat tidak terdaftar');

    if (_permissionDenied) {
      return _Health(Icons.bluetooth_disabled_rounded, s.bad, s.badContainer, 'Izin Bluetooth diperlukan',
          'Aplikasi butuh izin Bluetooth untuk mencari dan memakai printer.');
    }
    if (serverDown) {
      return _Health(Icons.cloud_off_rounded, s.bad, s.badContainer, 'Tidak terhubung ke server',
          'Struk tetap aman dan akan dicetak saat koneksi kembali.');
    }
    if (printer == PrinterConnectionState.connecting) {
      return _Health(Icons.bluetooth_searching_rounded, scheme.onSurfaceVariant, scheme.surfaceContainerHigh,
          'Menghubungkan printer', 'Pastikan printer menyala dan dekat dengan HP ini.');
    }
    if (printer != PrinterConnectionState.connected && _printerService.reconnectPaused && !_searching) {
      return _Health(Icons.link_off_rounded, s.warn, s.warnContainer, 'Printer diputus',
          'Struk tidak dicetak sampai printer dihubungkan lagi.');
    }
    if (printer != PrinterConnectionState.connected) {
      return _Health(Icons.print_disabled_outlined, s.warn, s.warnContainer, 'Printer belum terhubung',
          'Hubungkan printer Bluetooth supaya struk bisa tercetak.');
    }
    if (_pollStatus.startsWith('Mencetak')) {
      return _Health(Icons.print_rounded, s.ok, s.okContainer, _pollStatus, 'Struk sedang dikirim ke printer.');
    }
    return _Health(Icons.check_rounded, s.ok, s.okContainer, 'Siap mencetak',
        'Struk tercetak otomatis setiap transaksi selesai.');
  }

  Widget _buildStationTab(BuildContext context) {
    final cfg = widget.config;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final health = _health(context);
    final connected = _printerService.currentState == PrinterConnectionState.connected;
    // Something is connected, searching, or retrying a printer in the background.
    final showStop = connected ||
        _searching ||
        _printerService.currentState == PrinterConnectionState.connecting ||
        (_printerService.hasRememberedPrinter && !_printerService.reconnectPaused);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final mismatch = _paperMismatch();
    final stationName = switch (cfg.stationType) {
      'cashier' => 'Kasir',
      'kitchen' => 'Dapur',
      _ => cfg.stationId,
    };

    return Scaffold(
      appBar: AppBar(
        title: Image.asset(AppTheme.logo(context, 'logotype'), height: 24),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              if (v == 'reset') _resetDevice();
              if (v == 'privacy') StationNative.openUrl(StationNative.privacyUrl);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'privacy',
                child: ListTile(leading: Icon(Icons.shield_outlined), title: Text('Kebijakan privasi'), contentPadding: EdgeInsets.zero),
              ),
              PopupMenuItem(
                value: 'reset',
                child: ListTile(leading: Icon(Icons.restart_alt_rounded), title: Text('Reset perangkat'), contentPadding: EdgeInsets.zero),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              children: [
                Text(stationName, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 20),
                AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 300),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: health.background,
                    borderRadius: BorderRadius.circular(AppTheme.radiusCard + 4),
                  ),
                  child: AnimatedSwitcher(
                    duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
                    child: Column(
                      key: ValueKey(health.title),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            _StatusIcon(icon: health.icon, color: scheme.surfaceContainerLowest, background: health.color, size: 52),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(health.title, style: theme.textTheme.titleLarge),
                                  const SizedBox(height: 2),
                                  Text(
                                    health.subtitle,
                                    style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurface.withValues(alpha: 0.72)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (_permissionDenied)
                          FilledButton.icon(
                            onPressed: openAppSettings,
                            icon: const Icon(Icons.settings_rounded),
                            label: const Text('Buka pengaturan'),
                          )
                        else if (connected)
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: _testPrint,
                                  icon: const Icon(Icons.receipt_long_rounded),
                                  label: const Text('Tes cetak'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _searching ? null : _pickPrinter,
                                  child: _searching ? const _ButtonSpinner() : const Text('Ganti printer'),
                                ),
                              ),
                            ],
                          )
                        else
                          FilledButton.icon(
                            onPressed: _searching ? null : _pickPrinter,
                            icon: _searching ? const _ButtonSpinner() : const Icon(Icons.bluetooth_searching_rounded),
                            label: Text(_searching ? 'Mencari printer…' : 'Hubungkan printer'),
                          ),
                        if (!_permissionDenied && showStop) ...[
                          const SizedBox(height: 10),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                            ),
                            onPressed: _stopPrinter,
                            icon: Icon(connected ? Icons.link_off_rounded : Icons.stop_circle_outlined),
                            label: Text(connected ? 'Putuskan printer' : 'Berhenti mencari printer'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (mismatch != null) ...[
                  const SizedBox(height: 12),
                  _Notice(icon: Icons.warning_amber_rounded, text: mismatch, warn: true),
                ],
                const SizedBox(height: 24),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text('Status', style: theme.textTheme.titleMedium),
                ),
                Card(
                  clipBehavior: Clip.antiAlias,
                  // each row is its own accessibility node; the Kertas row is a button
                  semanticContainer: false,
                  child: Column(
                    children: [
                      _DetailRow(icon: Icons.bluetooth_rounded, label: 'Printer', value: _printerStatus),
                      const Divider(indent: 68),
                      _DetailRow(
                        icon: Icons.storefront_rounded,
                        label: 'Station',
                        value: '$stationName (${cfg.stationId}) · ${cfg.tenantId}',
                      ),
                      const Divider(indent: 68),
                      _DetailRow(icon: Icons.straighten_rounded, label: 'Kertas', value: _paperText(), onTap: _pickPaper),
                      const Divider(indent: 68),
                      _DetailRow(icon: Icons.sync_rounded, label: 'Server', value: _pollStatus),
                      const Divider(indent: 68),
                      _DetailRow(icon: Icons.bolt_rounded, label: 'Real-time', value: _pushStatus),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const _Notice(
                  icon: Icons.info_outline_rounded,
                  text: 'Biarkan aplikasi ini aktif selama shift. Di Android, struk tetap tercetak '
                      'walau aplikasi lain sedang dibuka.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Health {
  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String subtitle;

  const _Health(this.icon, this.color, this.background, this.title, this.subtitle);
}

class _StatusIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  const _StatusIcon({required this.icon, required this.color, required this.background, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Icon(icon, color: color, size: size * 0.5),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _DetailRow({required this.icon, required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 19, color: scheme.secondary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 1),
                      Text(value, style: theme.textTheme.titleSmall),
                    ],
                  ),
                ),
                if (onTap != null) Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool warn;

  const _Notice({required this.icon, required this.text, this.warn = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = AppTheme.status(context);
    final fg = warn ? s.warn : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warn ? s.warnContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppTheme.radiusField),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(color: warn ? scheme.onSurface : scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _ButtonSpinner extends StatelessWidget {
  const _ButtonSpinner();

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2.2, color: Theme.of(context).colorScheme.onSurfaceVariant),
      );
}
