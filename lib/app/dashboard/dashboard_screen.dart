// dashboard_screen.dart
//
// Replicates the web backoffice dashboard: KPI stat cards, a revenue trend
// line chart, and an order breakdown donut chart. Fetches on open and via
// pull-to-refresh.

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'dashboard_models.dart';
import 'dashboard_stats_service.dart';

class DashboardScreen extends StatefulWidget {
  final DashboardStatsService statsService;

  const DashboardScreen({super.key, required this.statsService});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  DashboardStats? _stats;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final json = await widget.statsService.fetch();
      if (mounted) setState(() => _stats = DashboardStats.fromJson(json));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Dashboard')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _stats == null) {
      return const _Skeleton();
    }
    if (_error != null) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      return ListView(
        padding: const EdgeInsets.all(32),
        children: [
          const SizedBox(height: 48),
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(color: scheme.surfaceContainerHigh, shape: BoxShape.circle),
              child: Icon(Icons.cloud_off_rounded, size: 40, color: scheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 24),
          Text('Dashboard tidak bisa dimuat', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'Ringkasan penjualan lengkap tetap ada di backoffice Qash.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          Center(
            child: OutlinedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Coba lagi'),
            ),
          ),
        ],
      );
    }
    final stats = _stats!;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: [for (final card in stats.kpiCards) _KpiCardTile(card)],
        ),
        const SizedBox(height: 16),
        _RevenueTrendCard(trend: stats.revenueTrend),
        const SizedBox(height: 16),
        _OrderBreakdownCard(breakdown: stats.orderBreakdown),
      ],
    );
  }
}

class _KpiCardTile extends StatelessWidget {
  final KpiCard card;

  const _KpiCardTile(this.card);

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    card.label.toUpperCase(),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: card.iconBackground,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(card.icon, color: card.iconColor, size: 18),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              card.value,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            Row(
              children: [
                Icon(card.trend.icon, color: card.trend.color, size: 14),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    card.trend.label,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: card.trend.color),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueTrendCard extends StatelessWidget {
  final RevenueTrend trend;

  const _RevenueTrendCard({required this.trend});

  @override
  Widget build(BuildContext context) {
    final maxY = trend.series.isEmpty
        ? 1.0
        : trend.series.reduce((a, b) => a > b ? a : b) * 1.2;
    final labelStep = (trend.labels.length / 5).ceil().clamp(1, 1000);
    final primary = Theme.of(context).colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tren Pendapatan', style: Theme.of(context).textTheme.titleMedium),
            Text('Pendapatan lunas dan bayar-nanti per hari',
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            SizedBox(
              height: 220,
              child: trend.series.isEmpty
                  ? const Center(child: Text('Belum ada data'))
                  : LineChart(
                      LineChartData(
                        minY: 0,
                        maxY: maxY == 0 ? 1 : maxY,
                        gridData: const FlGridData(drawVerticalLine: false),
                        titlesData: FlTitlesData(
                          leftTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: true, reservedSize: 40),
                          ),
                          topTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          rightTitles: const AxisTitles(
                              sideTitles: SideTitles(showTitles: false)),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 28,
                              interval: labelStep.toDouble(),
                              getTitlesWidget: (value, meta) {
                                final i = value.toInt();
                                if (i < 0 || i >= trend.labels.length) {
                                  return const SizedBox.shrink();
                                }
                                if (i % labelStep != 0) {
                                  return const SizedBox.shrink();
                                }
                                return Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(trend.labels[i],
                                      style: const TextStyle(fontSize: 10)),
                                );
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(show: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [
                              for (var i = 0; i < trend.series.length; i++)
                                FlSpot(i.toDouble(), trend.series[i]),
                            ],
                            isCurved: true,
                            color: primary,
                            barWidth: 3,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: primary.withValues(alpha: 0.15),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderBreakdownCard extends StatelessWidget {
  final OrderBreakdown breakdown;

  const _OrderBreakdownCard({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final completedColor = scheme.primary;
    final pendingColor = scheme.tertiary;
    final cancelledColor = scheme.error;
    final total = breakdown.total;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Rincian Pesanan', style: Theme.of(context).textTheme.titleMedium),
            Text('Pembayaran selesai, tertunda, dan batal',
                style: TextStyle(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            SizedBox(
              height: 180,
              child: total == 0
                  ? const Center(child: Text('Belum ada data'))
                  : PieChart(
                      PieChartData(
                        centerSpaceRadius: 50,
                        sectionsSpace: 3,
                        sections: [
                          if (breakdown.completed > 0)
                            PieChartSectionData(
                              value: breakdown.completed.toDouble(),
                              color: completedColor,
                              showTitle: false,
                              radius: 40,
                            ),
                          if (breakdown.pending > 0)
                            PieChartSectionData(
                              value: breakdown.pending.toDouble(),
                              color: pendingColor,
                              showTitle: false,
                              radius: 40,
                            ),
                          if (breakdown.cancelled > 0)
                            PieChartSectionData(
                              value: breakdown.cancelled.toDouble(),
                              color: cancelledColor,
                              showTitle: false,
                              radius: 40,
                            ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 16),
            _legendRow(context, 'Selesai', completedColor, breakdown.completed),
            _legendRow(context, 'Tertunda', pendingColor, breakdown.pending),
            _legendRow(context, 'Batal', cancelledColor, breakdown.cancelled),
          ],
        ),
      ),
    );
  }

  Widget _legendRow(BuildContext context, String label, Color color, int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
          Text('$count', style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

/// Placeholder shaped like the loaded dashboard (KPI grid, two charts).
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme.surfaceContainerHigh;
    Widget block(double h) => Container(
          height: h,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(20)),
        );
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.4,
          children: [for (var i = 0; i < 4; i++) block(0)],
        ),
        const SizedBox(height: 16),
        block(300),
        const SizedBox(height: 16),
        block(260),
      ],
    );
  }
}
