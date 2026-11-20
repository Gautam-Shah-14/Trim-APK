import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/config.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/validators.dart';
import '../../widgets/common.dart';
import 'auth_controller.dart';

class SignupPage extends StatefulWidget {
  const SignupPage({super.key});
  @override
  State<SignupPage> createState() => _SignupPageState();
}

class _SignupPageState extends State<SignupPage> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _id = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  bool _hide = true;
  final auth = AuthController.to;

  @override
  void initState() {
    super.initState();
    auth.clearErrors();
  }

  @override
  void dispose() {
    for (final c in [_name, _id, _pw, _pw2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    // Clear stale server errors so validators can re-run.
    auth.fieldErrors.clear();
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final id = _id.text.trim();
    final isEmail = Validators.looksLikeEmail(id);

    if (isEmail) {
      // Email entered: go through OTP verification first.
      Get.toNamed(Routes.emailOtp, arguments: {
        'email': id,
        'fullName': _name.text,
        'password': _pw.text,
      });
    } else {
      // Phone-only signup: register directly (no email verification needed).
      if (await auth.register(_name.text, id, _pw.text)) {
        Get.offAllNamed(Routes.home);
      } else {
        _form.currentState!.validate();
      }
    }
  }

  String? _server(String field) => auth.fieldErrors[field];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create account')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: Form(
            key: _form,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Obx(() => auth.error.value == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: TrimSpace.s4),
                      child: InlineBanner(auth.error.value!))),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                    labelText: 'Full name', prefixIcon: Icon(Icons.badge_outlined)),
                validator: (v) => Validators.fullName(v) ?? _server('fullName'),
              ),
              const SizedBox(height: TrimSpace.s4),
              TextFormField(
                controller: _id,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                    labelText: 'Phone number or email',
                    helperText: 'We never share it with salons without a booking',
                    prefixIcon: Icon(Icons.alternate_email)),
                validator: (v) =>
                    Validators.identifier(v) ?? _server('phone') ?? _server('email'),
              ),
              const SizedBox(height: TrimSpace.s4),
              TextFormField(
                controller: _pw,
                obscureText: _hide,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'Password',
                  helperText: 'At least 8 characters with a letter and a number',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _hide ? 'Show password' : 'Hide password',
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) => Validators.newPassword(v) ?? _server('password'),
              ),
              const SizedBox(height: TrimSpace.s4),
              TextFormField(
                controller: _pw2,
                obscureText: _hide,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                    labelText: 'Confirm password', prefixIcon: Icon(Icons.lock_reset)),
                validator: (v) => v != _pw.text ? 'Passwords do not match' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: TrimSpace.s5),
              Obx(() => BusyButton(label: 'Create account', busy: auth.busy.value, onPressed: _submit)),
              const SizedBox(height: TrimSpace.s3),
              Text.rich(
                TextSpan(
                  style: Theme.of(context).textTheme.bodySmall,
                  children: [
                    const TextSpan(text: 'By continuing you agree to the '),
                    _link(context, 'Terms of Use', AppConfig.termsUrl),
                    const TextSpan(text: ' and '),
                    _link(context, 'Privacy Policy', AppConfig.privacyUrl),
                    const TextSpan(text: '.'),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
            ]),
          ),
        ),
      ),
    );
  }

  InlineSpan _link(BuildContext c, String text, String url) => WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: InkWell(
          onTap: () => openUrl(url),
          child: Text(text,
              style: Theme.of(c).textTheme.bodySmall?.copyWith(
                  color: c.pal.amberDeep, decoration: TextDecoration.underline)),
        ),
      );
}
