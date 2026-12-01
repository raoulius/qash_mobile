// failed_jobs_screen.dart
//
// "Gagal" tab: the print jobs the queue gave up on (kept locally, newest
// first) with a reprint button. Reprint re-enqueues the cached payload; the
// poll service reports the outcome to Laravel.

import 'dart:async';
import 'package:flutter/material.dart';
import '../theme.dart';
import 'print_queue.dart';

class FailedJobsScreen extends StatefulWidget {
  final PrintQueue printQueue;

  const FailedJobsScreen({super.key, required this.printQueue});

  @override
  State<FailedJobsScreen> createState() => _FailedJobsScreenState();
}

class _FailedJobsScreenState extends State<FailedJobsScreen> {
  List<PrintJob> _jobs = const [];
  StreamSubscription<PrintJob>? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = widget.printQueue.jobUpdates.listen((_) => _load());
  }

  Future<void> _load() async {
    final jobs = await widget.printQueue.failedJobs();
    if (mounted) setState(() => _jobs = jobs);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: Image.asset(AppTheme.logo(context, 'logotype'), height: 24)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text('Gagal cetak', style: theme.textTheme.headlineMedium),
          ),
          Expanded(
            child: _jobs.isEmpty
                ? const _Empty()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                    itemCount: _jobs.length + 1,
                    separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 16 : 12),
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return Text(
                          '${_jobs.length} struk belum tercetak. Nyalakan printer, lalu cetak ulang.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                        );
                      }
                      final job = _jobs[i - 1];
                      return _JobCard(
                        title: _title(job),
                        when: _when(job),
                        reason: job.lastError?.replaceFirst('Bad state: ', '') ?? 'Gagal dicetak',
                        onReprint: () => _reprint(job),
                        onRemove: () => _remove(job),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _reprint(PrintJob job) async {
    await widget.printQueue.reprint(job.id);
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('${_title(job)} dicetak ulang')));
  }

  /// Already reported failed to the server; this only clears the local list.
  Future<void> _remove(PrintJob job) async {
    await widget.printQueue.remove(job.id);
    await _load();
  }

  static String _title(PrintJob job) {
    final p = job.receiptJson;
    final header = p['header'] is Map ? p['header'] as Map : const {};
    final type = switch (p['_jobType']) {
      'kitchen_ticket' => 'Dapur',
      'waiter_ticket' => 'Pelayan',
      'table_qr' => 'QR Meja',
      'session_open' => 'Buka sesi',
      'session_close' => 'Tutup sesi',
      'test_print' => 'Tes cetak',
      _ => 'Struk',
    };
    final ref = header['orderNumber'] ?? p['tableName'] ?? header['tableNumber'];
    return ref == null ? type : '$type #$ref';
  }

  /// Job ids are microsecond timestamps (see PrintQueue.enqueue).
  static String _when(PrintJob job) {
    final us = int.tryParse(job.id);
    if (us == null) return '';
    final t = DateTime.fromMicrosecondsSinceEpoch(us);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }
}

class _JobCard extends StatelessWidget {
  final String title, when, reason;
  final VoidCallback onReprint, onRemove;

  const _JobCard({
    required this.title,
    required this.when,
    required this.reason,
    required this.onReprint,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = AppTheme.status(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: s.badContainer, shape: BoxShape.circle),
                  child: Icon(Icons.receipt_long_rounded, size: 20, color: s.bad),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
                          Text(when, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          const SizedBox(width: 8),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(reason, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const SizedBox(width: 54),
                FilledButton.tonalIcon(
                  onPressed: onReprint,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                  ),
                  icon: const Icon(Icons.print_rounded, size: 18),
                  label: const Text('Cetak ulang'),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Hapus dari daftar',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = AppTheme.status(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(color: s.okContainer, shape: BoxShape.circle),
              child: Icon(Icons.task_alt_rounded, size: 42, color: s.ok),
            ),
            const SizedBox(height: 24),
            Text('Semua struk tercetak', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                'Kalau ada struk yang gagal dicetak, struk itu muncul di sini dan bisa dicetak ulang.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
