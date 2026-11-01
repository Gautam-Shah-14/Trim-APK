import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/session_controller.dart';
import '../core/config.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// Splash: restore the session then route.
class BootPage extends StatefulWidget {
  const BootPage({super.key});
  @override
  State<BootPage> createState() => _BootPageState();
}

class _BootPageState extends State<BootPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Get.find<SessionController>().boot());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Image.asset('assets/images/salon-pin-512.png', width: 120, height: 120),
            const SizedBox(height: 16),
            Text('Trim Salon', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 24),
            const CircularProgressIndicator(),
          ]),
        ),
      );
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _id = TextEditingController();
  final _pw = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _hide = true;

  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    final p = pal(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Center(child: Image.asset('assets/images/salon-pin-512.png', width: 112, height: 112)),
                  const SizedBox(height: 12),
                  Text('Trim Salon', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text('Sign in with your salon staff or owner account',
                      textAlign: TextAlign.center, style: TrimText.bodySmall.copyWith(color: p.inkMuted)),
                  const SizedBox(height: 32),
                  TextFormField(
                    controller: _id,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Phone or email', prefixIcon: Icon(Icons.person_outline)),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Enter your phone or email' : null,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _pw,
                    obscureText: _hide,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _hide ? 'Show password' : 'Hide password',
                        icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                    validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                    onFieldSubmitted: (_) => _submit(s),
                  ),
                  Obx(() => s.loginError.value == null
                      ? const SizedBox(height: 16)
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(s.loginError.value!, style: TrimText.bodySmall.copyWith(color: p.danger, fontWeight: FontWeight.w600)),
                        )),
                  Obx(() => BigButton(label: 'Sign in', busy: s.loggingIn.value, onPressed: () => _submit(s))),
                  const SizedBox(height: 16),
                  TextButton(onPressed: () => openWebsite('/contact'), child: const Text('Forgot password? Contact support')),
                  if (AppConfig.useMock)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Demo mode (no backend). Try: owner, multi, stylist, reception, expired, pastdue, starter with any 8+ char password.',
                        textAlign: TextAlign.center,
                        style: TrimText.caption.copyWith(color: p.inkMuted),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _submit(SessionController s) {
    if (_form.currentState?.validate() ?? false) s.login(_id.text, _pw.text);
  }
}

class SalonSwitcherPage extends StatelessWidget {
  const SalonSwitcherPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = Get.find<SessionController>();
    return Scaffold(
      appBar: AppBar(title: const Text('Choose a salon'), actions: [
        TextButton(onPressed: s.logout, child: const Text('Sign out')),
      ]),
      body: Obx(() => ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: s.memberships.length,
            itemBuilder: (_, i) {
              final m = s.memberships[i];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  minVerticalPadding: 18,
                  leading: MediaAvatar(name: m.salonName),
                  title: Text(m.salonName, style: TrimText.title),
                  subtitle: Text('Signed in as ${m.roleName}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => s.selectSalon(m),
                ),
              );
            },
          )),
    );
  }
}
