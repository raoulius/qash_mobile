import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import 'config_service.dart';
import 'device_config.dart';
import '../station_native.dart';

/// Pairing codes are 4–12 chars (4 today, 8 once the server sets
/// QASH_PRINT_PAIRING_CODE_LENGTH=8), single-use, valid 15 minutes.
String? validatePairingCode(String? v) {
  final n = v?.trim().length ?? 0;
  return n < 4 || n > 12 ? 'Harus 4–12 karakter' : null;
}

/// Shown on first launch (no saved config). The cashier enters only the
/// pairing code from the backoffice Print Stations page — the server resolves
/// it to a tenant and hands back that tenant's own api_base_url.
class SetupScreen extends StatefulWidget {
  final void Function(DeviceConfig config) onActivated;

  const SetupScreen({super.key, required this.onActivated});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _tokenController = TextEditingController();
  bool _loading = false;
  String? _error;

  Future<void> _activate() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { _loading = true; _error = null; });
    try {
      final config = await ConfigService.activate(_tokenController.text);
      widget.onActivated(config);
    } catch (e) {
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _tokenController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Image.asset(AppTheme.logo(context, 'logotype'), height: 30),
                    ),
                    const SizedBox(height: 40),
                    Text('Pasangkan print station', style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 10),
                    Text(
                      'HP ini akan mencetak struk otomatis untuk satu printer di outlet kamu.',
                      style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 28),
                    const _Steps(steps: [
                      'Di backoffice Qash, buka Print Stations',
                      'Pilih printer, lalu klik Hubungkan',
                      'Masukkan kode pemasangan di bawah',
                    ]),
                    const SizedBox(height: 28),
                    Text('Kode pemasangan', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _tokenController,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.go,
                      onFieldSubmitted: (_) => _loading ? null : _activate(),
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(12),
                        FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9 ]')),
                      ],
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineSmall?.copyWith(letterSpacing: 8, fontWeight: FontWeight.w800),
                      decoration: InputDecoration(
                        hintText: 'ABCD',
                        hintStyle: theme.textTheme.headlineSmall?.copyWith(
                          letterSpacing: 8,
                          color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
                        ),
                        contentPadding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                      ),
                      validator: validatePairingCode,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Kode hanya berlaku sekali, selama 15 menit.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: _error == null
                          ? const SizedBox(width: double.infinity)
                          : Padding(
                              padding: const EdgeInsets.only(top: 16),
                              child: _ErrorBanner(message: _error!),
                            ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _loading ? null : _activate,
                      child: _loading
                          ? SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.onSurfaceVariant),
                            )
                          : const Text('Pasangkan'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => StationNative.openUrl(StationNative.privacyUrl),
                      child: const Text('Kebijakan privasi'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  final List<String> steps;

  const _Steps({required this.steps});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < steps.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: scheme.secondaryContainer, shape: BoxShape.circle),
                      child: Text(
                        '${i + 1}',
                        style: theme.textTheme.labelLarge?.copyWith(color: scheme.onSecondaryContainer),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(child: Text(steps[i], style: theme.textTheme.bodyMedium)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(AppTheme.radiusField),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
