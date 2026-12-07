import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import 'app_entry_screen.dart';
import 'auth_common.dart';

/// Password recovery & alternative mobile-number OTP sign-in.
///
/// Method 1: FirebaseAuth.sendPasswordResetEmail (email link).
/// Method 2: FirebaseAuth.verifyPhoneNumber (SMS OTP sign-in & recovery).
class PasswordRecoveryScreen extends StatefulWidget {
  final String initialEmail;

  const PasswordRecoveryScreen({super.key, this.initialEmail = ''});

  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email = TextEditingController(text: widget.initialEmail);
  final TextEditingController _phone = TextEditingController(text: '+91');
  final TextEditingController _otp = TextEditingController();

  bool _usePhoneOtp = false;
  bool _loading = false;
  String? _verificationId;
  String? _message;
  bool _isError = false;

  @override
  void dispose() {
    _email.dispose();
    _phone.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _sendEmailReset() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _message = null;
    });
    final outcome = await AuthService().sendPasswordReset(_email.text);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _message = outcome.success
          ? '${outcome.message} (Please also check your Spam/Junk folder.)'
          : outcome.message;
      _isError = !outcome.success;
    });
  }

  Future<void> _sendPhoneOtp() async {
    FocusScope.of(context).unfocus();
    final phone = _phone.text.trim();
    if (phone.length < 10 || !phone.startsWith('+')) {
      setState(() {
        _isError = true;
        _message = 'Enter mobile number with country code, e.g. +919876543210';
      });
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (PhoneAuthCredential cred) async {
          await FirebaseAuth.instance.signInWithCredential(cred);
          if (mounted) AppEntryScreen.restart(context);
        },
        verificationFailed: (FirebaseAuthException e) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _isError = true;
            _message = e.message ?? 'Could not send SMS OTP (${e.code}).';
          });
        },
        codeSent: (String verificationId, int? resendToken) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _verificationId = verificationId;
            _isError = false;
            _message = 'OTP sent to $phone. Enter the 6-digit code below.';
          });
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _isError = true;
        _message = 'Phone verification failed: $e';
      });
    }
  }

  Future<void> _verifyOtp() async {
    final code = _otp.text.trim();
    if (_verificationId == null || code.length < 6) {
      setState(() {
        _isError = true;
        _message = 'Enter the 6-digit OTP code.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final cred = PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: code,
      );
      await FirebaseAuth.instance.signInWithCredential(cred);
      if (!mounted) return;
      AppEntryScreen.restart(context);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _isError = true;
        _message = e.message ?? 'Invalid OTP code (${e.code}).';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      emoji: '🔑',
      title: 'Account recovery',
      subtitle: _usePhoneOtp
          ? 'Sign in using an SMS OTP sent to your mobile number.'
          : "Enter your account email and we'll send you a secure reset link.",
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment<bool>(value: false, icon: Icon(Icons.email_outlined), label: Text('Email Reset')),
            ButtonSegment<bool>(value: true, icon: Icon(Icons.sms_outlined), label: Text('Mobile OTP')),
          ],
          selected: {_usePhoneOtp},
          onSelectionChanged: (v) {
            setState(() {
              _usePhoneOtp = v.first;
              _message = null;
            });
          },
        ),
        const SizedBox(height: 16),
        if (_message != null) AuthMessageBanner(message: _message!, isError: _isError),
        if (!_usePhoneOtp)
          Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthTextField(
                  controller: _email,
                  label: 'Email',
                  hint: 'your@email.com',
                  icon: Icons.email_outlined,
                  keyboardType: TextInputType.emailAddress,
                  validator: AuthValidators.email,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.done,
                ),
                const SizedBox(height: 8),
                AuthPrimaryButton(label: 'Send reset link', loading: _loading, onPressed: _sendEmailReset),
              ],
            ),
          )
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthTextField(
                controller: _phone,
                label: 'Mobile number',
                hint: '+919876543210',
                icon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
              const SizedBox(height: 8),
              if (_verificationId != null) ...[
                AuthTextField(
                  controller: _otp,
                  label: '6-digit SMS OTP',
                  hint: '123456',
                  icon: Icons.pin_outlined,
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                AuthPrimaryButton(label: 'Verify OTP & Sign in', loading: _loading, onPressed: _verifyOtp),
              ] else
                AuthPrimaryButton(label: 'Send SMS OTP', loading: _loading, onPressed: _sendPhoneOtp),
            ],
          ),
        const SizedBox(height: 16),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Back to sign in'),
        ),
      ],
    );
  }
}
