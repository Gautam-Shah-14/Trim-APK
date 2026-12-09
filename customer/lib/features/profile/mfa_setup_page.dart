import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/theme.dart';
import '../../core/api_exception.dart';
import '../../data/repositories.dart';
import '../../widgets/common.dart';

/// Full-screen page for MFA enable/disable.
class MfaSetupPage extends StatefulWidget {
  const MfaSetupPage({super.key});
  @override
  State<MfaSetupPage> createState() => _MfaSetupPageState();
}

class _MfaSetupPageState extends State<MfaSetupPage> {
  final repo = Get.find<AuthRepository>();
  final _code = TextEditingController();

  bool _busy = false;
  String? _error;

  // Setup flow states
  MfaSetup? _setup;
  List<String>? _backupCodes;

  @override
  void initState() {
    super.initState();
    _loadSetup();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _loadSetup() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final setup = await repo.mfaSetup();
      setState(() => _setup = setup);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _verifySetup() async {
    final code = _code.text.trim();
    if (code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codes = await repo.mfaVerifySetup(code);
      setState(() => _backupCodes = codes);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      setState(() => _busy = false);
    }
  }

  void _finish() {
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Set up two-factor auth')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: _backupCodes != null ? _buildBackupCodes(t) : _buildSetup(t),
        ),
      ),
    );
  }

  Widget _buildSetup(TextTheme t) {
    if (_setup == null) {
      return Center(
        child: _busy
            ? const CircularProgressIndicator()
            : _error != null
                ? Column(children: [
                    InlineBanner(_error!),
                    const SizedBox(height: TrimSpace.s4),
                    FilledButton(onPressed: _loadSetup, child: const Text('Retry')),
                  ])
                : const SizedBox.shrink(),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Scan this QR code with your authenticator app',
          style: t.bodyLarge, textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s4),
      Center(
        child: _buildQrImage(),
      ),
      const SizedBox(height: TrimSpace.s4),
      Text('Or enter this secret manually:', style: t.bodyMedium, textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s2),
      SelectableText(_setup!.secret,
          style: t.titleMedium?.copyWith(fontFamily: 'monospace', letterSpacing: 2),
          textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s5),
      if (_error != null)
        Padding(
            padding: const EdgeInsets.only(bottom: TrimSpace.s4),
            child: InlineBanner(_error!)),
      Text('Enter the code from your app to verify',
          style: t.bodyMedium, textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s3),
      TextFormField(
        controller: _code,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        maxLength: 6,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: const InputDecoration(labelText: 'Verification code', counterText: ''),
        style: t.headlineSmall,
        onFieldSubmitted: (_) => _verifySetup(),
      ),
      const SizedBox(height: TrimSpace.s4),
      BusyButton(label: 'Verify and enable', busy: _busy, onPressed: _verifySetup),
    ]);
  }

  Widget _buildQrImage() {
    final uri = _setup!.otpAuthUrl;
    if (uri.isNotEmpty) {
      return QrImageView(
        data: uri,
        version: QrVersions.auto,
        size: 200,
        backgroundColor: Colors.white,
        eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
        dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
      );
    }
    return Container(
      width: 200,
      height: 200,
      color: context.pal.surfaceWarm,
      child: Center(child: Text('QR unavailable', style: Theme.of(context).textTheme.bodySmall)),
    );
  }

  Widget _buildBackupCodes(TextTheme t) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Icon(Icons.check_circle_outline, size: 48, color: context.pal.success),
      const SizedBox(height: TrimSpace.s4),
      Text('Two-factor authentication enabled',
          style: t.headlineSmall, textAlign: TextAlign.center),
      const SizedBox(height: TrimSpace.s4),
      Container(
        padding: const EdgeInsets.all(TrimSpace.s4),
        decoration: BoxDecoration(
          color: context.pal.dangerSoft,
          borderRadius: TrimRadius.mdAll,
        ),
        child: Column(children: [
          Row(children: [
            Icon(Icons.warning_amber_rounded, color: context.pal.danger),
            const SizedBox(width: TrimSpace.s2),
            Expanded(
              child: Text('Save these backup codes now!',
                  style: t.titleSmall?.copyWith(color: context.pal.danger)),
            ),
          ]),
          const SizedBox(height: TrimSpace.s2),
          Text(
              'If you lose access to your authenticator app, you can use these codes to sign in. '
              'Each code can only be used once. Store them in a safe place.',
              style: t.bodySmall),
        ]),
      ),
      const SizedBox(height: TrimSpace.s4),
      Container(
        padding: const EdgeInsets.all(TrimSpace.s4),
        decoration: BoxDecoration(
          color: context.pal.surfaceRaised,
          borderRadius: TrimRadius.mdAll,
          border: Border.all(color: context.pal.line),
        ),
        child: Column(
          children: _backupCodes!
              .map((c) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: SelectableText(c,
                        style: t.titleMedium?.copyWith(
                            fontFamily: 'monospace', letterSpacing: 2)),
                  ))
              .toList(),
        ),
      ),
      const SizedBox(height: TrimSpace.s3),
      OutlinedButton.icon(
        onPressed: () {
          Clipboard.setData(ClipboardData(text: _backupCodes!.join('\n')));
          toast('Backup codes copied');
        },
        icon: const Icon(Icons.copy),
        label: const Text('Copy all codes'),
      ),
      const SizedBox(height: TrimSpace.s5),
      FilledButton(onPressed: _finish, child: const Text('I have saved these codes')),
    ]);
  }
}

/// Dialog to disable MFA (asks for current TOTP code).
class MfaDisableDialog extends StatefulWidget {
  const MfaDisableDialog({super.key});
  @override
  State<MfaDisableDialog> createState() => _MfaDisableDialogState();
}

class _MfaDisableDialogState extends State<MfaDisableDialog> {
  final _code = TextEditingController();
  final repo = Get.find<AuthRepository>();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _disable() async {
    final code = _code.text.trim();
    if (code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repo.mfaDisable(code);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Disable two-factor auth'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Enter your current authenticator code to confirm.'),
        const SizedBox(height: 12),
        if (_error != null) ...[
          InlineBanner(_error!),
          const SizedBox(height: 8),
        ],
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          maxLength: 6,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: const InputDecoration(labelText: 'Code', counterText: ''),
          onSubmitted: (_) => _disable(),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: _busy ? null : _disable, child: const Text('Disable')),
      ],
    );
  }
}
