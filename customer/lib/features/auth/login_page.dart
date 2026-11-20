import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../widgets/common.dart';
import 'auth_controller.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  bool _hide = true;
  final auth = AuthController.to;

  @override
  void initState() {
    super.initState();
    auth.clearErrors();
  }

  @override
  void dispose() {
    _id.dispose();
    _pw.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    if (await auth.login(_id.text, _pw.text)) {
      if (auth.pendingMfaToken != null) {
        Get.offAllNamed(Routes.mfaChallenge);
      } else {
        Get.offAllNamed(Routes.home);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(TrimSpace.s5),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _form,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: TrimLogo(height: 56)),
                  const SizedBox(height: TrimSpace.s6),
                  Text('Welcome back', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: TrimSpace.s1),
                  Text('Sign in to book your next trim.',
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(color: context.pal.inkMuted)),
                  const SizedBox(height: TrimSpace.s5),
                  Obx(() => auth.error.value == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: TrimSpace.s4),
                          child: InlineBanner(auth.error.value!))),
                  TextFormField(
                    controller: _id,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.username],
                    decoration: const InputDecoration(
                        labelText: 'Phone number or email', prefixIcon: Icon(Icons.person_outline)),
                    validator: Validators.identifier,
                  ),
                  const SizedBox(height: TrimSpace.s4),
                  TextFormField(
                    controller: _pw,
                    obscureText: _hide,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _hide ? 'Show password' : 'Hide password',
                        icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                    validator: Validators.password,
                  ),
                  const SizedBox(height: TrimSpace.s5),
                  Obx(() => BusyButton(label: 'Sign in', busy: auth.busy.value, onPressed: _submit)),
                  const SizedBox(height: TrimSpace.s3),
                  TextButton(
                    onPressed: () => Get.toNamed(Routes.signup),
                    child: const Text('New to Trim? Create an account'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
