import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../widgets/common.dart';
import 'auth_controller.dart';

/// MFA challenge screen shown after login when the server requires a second factor.
class MfaChallengePage extends StatefulWidget {
  const MfaChallengePage({super.key});
  @override
  State<MfaChallengePage> createState() => _MfaChallengePageState();
}

class _MfaChallengePageState extends State<MfaChallengePage> {
  final auth = AuthController.to;
  final _code = TextEditingController();
  final _backup = TextEditingController();
  bool _useBackup = false;

  @override
  void dispose() {
    _code.dispose();
    _backup.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final ok = _useBackup
        ? await auth.completeMfa(backupCode: _backup.text.trim())
        : await auth.completeMfa(code: _code.text.trim());
    if (ok) {
      Get.offAllNamed(Routes.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Two-factor authentication')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Obx(() => auth.error.value == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: TrimSpace.s4),
                    child: InlineBanner(auth.error.value!))),
            if (!_useBackup) ...[
              Text('Enter the 6-digit code from your authenticator app',
                  style: t.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: TrimSpace.s5),
              TextFormField(
                controller: _code,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                    labelText: 'Authentication code', counterText: ''),
                style: t.headlineSmall,
                onFieldSubmitted: (_) => _submit(),
              ),
            ] else ...[
              Text('Enter one of your backup codes',
                  style: t.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: TrimSpace.s5),
              TextFormField(
                controller: _backup,
                textAlign: TextAlign.center,
                maxLength: 8,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                    labelText: 'Backup code', counterText: ''),
                style: t.headlineSmall,
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
            const SizedBox(height: TrimSpace.s5),
            Obx(() => BusyButton(label: 'Verify', busy: auth.busy.value, onPressed: _submit)),
            const SizedBox(height: TrimSpace.s3),
            Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _useBackup = !_useBackup;
                  auth.clearErrors();
                }),
                child: Text(_useBackup
                    ? 'Use authenticator app instead'
                    : 'Use a backup code instead'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
