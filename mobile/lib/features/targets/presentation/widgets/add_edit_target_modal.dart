import 'package:flutter/material.dart';
import 'package:flutter/services.dart';


import '../../../../core/theme/colors.dart';
import '../../../../core/theme/typography.dart';
import '../../data/target_model.dart';

class TargetFormResult {
  final String name;
  final String url;
  final int checkIntervalSeconds;
  final int timeoutSeconds;
  final bool isEnabled;

  const TargetFormResult({
    required this.name,
    required this.url,
    required this.checkIntervalSeconds,
    required this.timeoutSeconds,
    required this.isEnabled,
  });
}

Future<TargetFormResult?> showAddEditTargetModal(
  BuildContext context, {
  MonitoredTarget? existing,
}) {
  return showModalBottomSheet<TargetFormResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      side: BorderSide(color: AppColors.border),
    ),
    builder: (context) => _AddEditTargetSheet(existing: existing),
  );
}

class _AddEditTargetSheet extends StatefulWidget {
  final MonitoredTarget? existing;
  const _AddEditTargetSheet({this.existing});

  @override
  State<_AddEditTargetSheet> createState() => _AddEditTargetSheetState();
}

class _AddEditTargetSheetState extends State<_AddEditTargetSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _url;
  late final TextEditingController _timeout;
  late int _interval;
  late bool _enabled;
  bool _submitting = false;

  static const _intervals = <int>[60, 300, 900, 3600];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _url = TextEditingController(text: e?.url ?? 'https://');
    _timeout = TextEditingController(text: (e?.timeoutSeconds ?? 5).toString());
    _interval = e?.checkIntervalSeconds ?? 300;
    _enabled = e?.isEnabled ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _timeout.dispose();
    super.dispose();
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    Navigator.of(context).pop(TargetFormResult(
      name: _name.text.trim(),
      url: _url.text.trim(),
      checkIntervalSeconds: _interval,
      timeoutSeconds: int.parse(_timeout.text.trim()),
      isEnabled: _enabled,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isEdit ? 'Edit target' : 'Add target',
                      style: AppTypography.title,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 18, color: AppColors.textSecondary),
                    style: IconButton.styleFrom(backgroundColor: AppColors.surfaceAlt),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Register an HTTP(S) endpoint for monitoring.',
                style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              _label('Name'),
              TextFormField(
                controller: _name,
                style: AppTypography.body,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'Production API'),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return 'Name is required.';
                  if (s.length > 100) return 'Name must be 100 characters or fewer.';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('URL'),
              TextFormField(
                controller: _url,
                style: AppTypography.body,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'https://api.example.com/health'),
                validator: (v) {
                  final s = (v ?? '').trim().toLowerCase();
                  if (s.isEmpty) return 'URL is required.';
                  if (!s.startsWith('http://') && !s.startsWith('https://')) {
                    return 'URL must start with http:// or https://';
                  }
                  final uri = Uri.tryParse(s);
                  if (uri == null || uri.host.isEmpty) return 'Enter a valid URL.';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              _label('Check interval'),
              DropdownButtonFormField<int>(
                initialValue: _intervals.contains(_interval) ? _interval : 300,
                dropdownColor: AppColors.surfaceAlt,
                style: AppTypography.body,
                decoration: const InputDecoration(),
                items: const [
                  DropdownMenuItem(value: 60, child: Text('1 minute')),
                  DropdownMenuItem(value: 300, child: Text('5 minutes')),
                  DropdownMenuItem(value: 900, child: Text('15 minutes')),
                  DropdownMenuItem(value: 3600, child: Text('1 hour')),
                ],
                onChanged: (v) => setState(() => _interval = v ?? 300),
              ),
              const SizedBox(height: 16),
              _label('Timeout (seconds)'),
              TextFormField(
                controller: _timeout,
                style: AppTypography.body,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(hintText: '5'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  if (n == null) return 'Timeout is required.';
                  if (n < 1 || n > 30) return 'Timeout must be between 1 and 30 seconds.';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Enable monitoring', style: AppTypography.bodyStrong),
                          const SizedBox(height: 2),
                          Text(
                            'Run scheduled checks for this target.',
                            style: AppTypography.caption.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                      activeThumbColor: AppColors.accent,
                      activeTrackColor: AppColors.accentMuted,
                      inactiveThumbColor: AppColors.textMuted,
                      inactiveTrackColor: AppColors.surfaceAlt,
                      trackOutlineColor: const WidgetStatePropertyAll(AppColors.border),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent),
                      )
                    : Text(isEdit ? 'Save changes' : 'Add target'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text,
          style: AppTypography.caption.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w500),
        ),
      );
}
