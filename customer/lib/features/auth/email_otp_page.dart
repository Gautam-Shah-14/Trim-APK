import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/api_exception.dart';
import '../../data/repositories.dart';
import '../../widgets/common.dart';
import 'auth_controller.dart';

/// OTP verification screen shown after signup when the user entered an email.
/// Expects `Get.arguments` to be a `Map` with keys:
/// `email`, `fullName`, `password`, and optional `phone`.
class EmailOtpPage extends StatefulWidget {
  const EmailOtpPage({super.key});
  @override
  State<EmailOtpPage> createState() => _EmailOtpPageState();
}

class _EmailOtpPageState extends State<EmailOtpPage> {
  late final String email;
  late final String fullName;
  late final String password;
  late final String? phone;

  final _controllers = List.generate(6, (_) => TextEditingController());
  final _focuses = List.generate(6, (_) => FocusNode());
  final auth = AuthController.to;
  final repo = Get.find<AuthRepository>();

  bool _busy = false;
  String? _error;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments as Map<String, dynamic>;
    email = args['email'] as String;
    fullName = args['fullName'] as String;
    password = args['password'] as String;
    phone = args['phone'] as String?;
    _sendOtp();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focuses) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _sendOtp() async {
    try {
      await repo.sendOtp(email);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    _startCooldown();
  }

  void _startCooldown() {
    _cooldown = 60;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() {
        _cooldown--;
        if (_cooldown <= 0) t.cancel();
      });
    });
  }

  String get _code => _controllers.map((c) => c.text).join();

  Future<void> _verify() async {
    final code = _code;
    if (code.length < 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final token = await repo.verifyOtp(email, code);
      if (await auth.registerWithEmail(
          fullName: fullName, email: email, password: password,
          phone: phone, emailVerificationToken: token)) {
        Get.offAllNamed(Routes.home);
      } else {
        setState(() => _error = auth.error.value);
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      setState(() => _busy = false);
    }
  }

  void _onDigit(int i, String value) {
    if (value.length > 1) {
      // Handle paste: distribute digits across boxes.
      final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
      for (var j = 0; j < 6; j++) {
        _controllers[j].text = j < digits.length ? digits[j] : '';
      }
      if (digits.length >= 6) {
        _focuses.last.unfocus();
        _verify();
      } else {
        final next = digits.length.clamp(0, 5);
        _focuses[next].requestFocus();
      }
      return;
    }
    if (value.isNotEmpty && i < 5) {
      _focuses[i + 1].requestFocus();
    }
    if (_code.length == 6) _verify();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify email')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(TrimSpace.s5),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('We sent a 6-digit code to', style: t.bodyLarge, textAlign: TextAlign.center),
            const SizedBox(height: TrimSpace.s1),
            Text(email,
                style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                textAlign: TextAlign.center),
            const SizedBox(height: TrimSpace.s5),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: TrimSpace.s4),
                child: InlineBanner(_error!),
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(6, (i) => Container(
                width: 48,
                margin: EdgeInsets.only(left: i > 0 ? 8 : 0),
                child: TextFormField(
                  controller: _controllers[i],
                  focusNode: _focuses[i],
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6, // allow paste
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(counterText: ''),
                  style: t.headlineSmall,
                  onChanged: (v) => _onDigit(i, v),
                ),
              )),
            ),
            const SizedBox(height: TrimSpace.s5),
            BusyButton(label: 'Verify', busy: _busy, onPressed: _verify),
            const SizedBox(height: TrimSpace.s3),
            Center(
              child: TextButton(
                onPressed: _cooldown > 0 ? null : _sendOtp,
                child: Text(_cooldown > 0 ? 'Resend code ($_cooldown s)' : 'Resend code'),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
