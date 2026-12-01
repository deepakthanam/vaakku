import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../data/format.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../ui/words.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  String? _sentTo, _error, _verificationId;
  ConfirmationResult? _webResult;

  FirebaseAuth get _auth => FirebaseAuth.instance;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  String _explain(Object e) {
    final t = context.t;
    if (e is FirebaseAuthException) {
      return switch (e.code) {
        'invalid-phone-number' => t.badPhone,
        'invalid-verification-code' || 'session-expired' || 'code-expired' => t.badCode,
        'too-many-requests' || 'quota-exceeded' => t.tooMany,
        'network-request-failed' => t.offline,
        _ => t.failed(e.message ?? e.code),
      };
    }
    return t.failed('$e');
  }

  void _fail(Object e) {
    if (mounted) setState(() => _error = _explain(e));
  }

  Future<void> _send() async {
    final number = normalisePhone(_phone.text);
    if (number == null) return setState(() => _error = context.t.badPhone);
    setState(() => _error = null);
    try {
      if (kIsWeb) {
        final r = await _auth.signInWithPhoneNumber(number);
        if (mounted) {
          setState(() {
            _webResult = r;
            _sentTo = number;
          });
        }
        return;
      }
      await _auth.verifyPhoneNumber(
        phoneNumber: number,
        verificationCompleted: (c) async {
          try {
            await _auth.signInWithCredential(c);
          } catch (e) {
            _fail(e);
          }
        },
        verificationFailed: _fail,
        codeSent: (id, _) {
          if (!mounted) return;
          setState(() {
            _verificationId = id;
            _sentTo = number;
          });
        },
        codeAutoRetrievalTimeout: (id) => _verificationId = id,
      );
    } catch (e) {
      _fail(e);
    }
  }

  Future<void> _verify() async {
    setState(() => _error = null);
    try {
      final code = _code.text.trim();
      if (_webResult != null) {
        await _webResult!.confirm(code);
      } else {
        await _auth.signInWithCredential(
          PhoneAuthProvider.credential(verificationId: _verificationId ?? '', smsCode: code),
        );
      }
    } catch (e) {
      _fail(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = AppScope.of(context);
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))];
    return Sheet(
      children: [
        const Gap(16),
        Container(
          color: Tint.board,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.appName, style: context.text.displayLarge),
              const Gap(8),
              Text(t.tagline, style: context.text.titleLarge),
            ],
          ),
        ),
        const Gap(28),
        if (_sentTo == null) ...[
          Text(t.pickLanguage, style: context.text.titleMedium),
          const Gap(8),
          LanguagePicker(value: s.language, onPick: s.setLanguage),
          const Gap(24),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            inputFormatters: digits,
            autofillHints: const [AutofillHints.telephoneNumber],
            style: context.text.headlineMedium,
            decoration: InputDecoration(labelText: t.phoneNumber, prefixText: '+91 '),
            onSubmitted: (_) => _send(),
          ),
          const Gap(12),
          BusyButton(label: t.sendCode, onPressed: _send),
        ] else ...[
          Text(t.enterCode(_sentTo!), style: context.text.titleLarge),
          const Gap(12),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            autofillHints: const [AutofillHints.oneTimeCode],
            style: context.text.displayMedium!.copyWith(letterSpacing: 8),
            decoration: InputDecoration(labelText: t.smsCode, counterText: ''),
            onSubmitted: (_) => _verify(),
          ),
          const Gap(12),
          BusyButton(label: t.signIn, onPressed: _verify),
          TextButton(
            onPressed: () => setState(() {
              _sentTo = null;
              _webResult = null;
              _error = null;
              _code.clear();
            }),
            child: Text(t.changeNumber),
          ),
        ],
        if (_error != null) ...[const Gap(16), Notice(_error!)],
      ],
    );
  }
}
