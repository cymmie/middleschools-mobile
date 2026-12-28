import 'package:flutter/material.dart';
import '../../host/api_client.dart';
import '../../host/expo_icons.dart';
import '../../host/theme.dart';
import '../../host/widgets.dart';

/// Distinct Confirm your email section (Zenas 2026-12-28).
/// Brevo emails a 6-digit code; the student types it here to
/// validate. Same code flow on mobile and PWA, no confirmation
/// link and nothing to copy from a link. Shown after mobile
/// signup, after login while still unconfirmed, and from the
/// unverified banner. The account keeps working while
/// unconfirmed: Continue never locks the student out. Existing
/// accounts are grandfathered server-side and never see this as
/// a requirement.
class ConfirmEmailScreen extends StatefulWidget {
  final String email;
  final VoidCallback? onContinue;
  const ConfirmEmailScreen({super.key, required this.email,
      this.onContinue});
  @override State<ConfirmEmailScreen> createState() =>
      _ConfirmEmailScreenState();
}

class _ConfirmEmailScreenState extends State<ConfirmEmailScreen> {
  late final emailCtl = TextEditingController(text: widget.email);
  final codeCtl = TextEditingController();
  bool working = false;
  bool confirmed = false;
  String? error;

  @override void dispose() { emailCtl.dispose(); codeCtl.dispose(); super.dispose(); }

  Future<void> _confirm() async {
    if (working) return;
    final code = codeCtl.text.replaceAll(RegExp(r'\s'), '');
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => error = 'Enter the 6-digit code from your email.');
      return;
    }
    setState(() { working = true; error = null; });
    try {
      await ApiClient.instance.confirmEmail(emailCtl.text, code);
      try { await ApiClient.instance.refreshMe(); } catch (_) {}
      if (mounted) setState(() { confirmed = true; working = false; });
    } catch (e) {
      if (mounted) setState(() { working = false; error = '$e'; });
    }
  }

  Future<void> _resend() async {
    if (working) return;
    setState(() { working = true; error = null; });
    try {
      final msg = await ApiClient.instance
          .resendConfirmation(emailCtl.text);
      if (mounted) { setState(() => working = false); snack(context, msg); }
    } catch (e) {
      if (mounted) setState(() { working = false; error = '$e'; });
    }
  }

  void _continue() {
    if (widget.onContinue != null) {
      widget.onContinue!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(confirmed);
    }
  }

  @override Widget build(BuildContext c) => Theme(
    data: msTheme(Brightness.light),
    child: Scaffold(
      backgroundColor: const Color(0xFFFFFEF9),
      body: Stack(children: [
        const MsLoginStripes(),
        SafeArea(child: ListView(
          padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
          children: [
            Center(child: Container(
              width: 92, height: 92,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 30,
                      offset: Offset(0, 16)),
                  BoxShadow(color: Color(0x14FFC531), blurRadius: 44,
                      offset: Offset(0, 10)),
                ]),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Image.asset('assets/icon/icon-512.png',
                    fit: BoxFit.cover)))),
            const SizedBox(height: 18),
            const Center(child: Text('MiddleSchools',
              style: TextStyle(fontSize: 37, fontWeight: FontWeight.w900,
                  letterSpacing: -1))),
            const SizedBox(height: 6),
            Center(child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final col in [MsColors.red, MsColors.yellow, MsColors.green])
                Container(width: 44, height: 3, color: col),
            ])),
            const SizedBox(height: 34),
            MsCard(padding: const EdgeInsets.all(20), radius: 24,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(width: 48, height: 48,
                      decoration: BoxDecoration(
                        color: confirmed
                            ? const Color(0xFFDFF5E5)
                            : const Color(0xFFFFF0C2),
                        shape: BoxShape.circle),
                      child: Icon(confirmed
                          ? ExpoIcons.check_circle
                          : ExpoIcons.mail_outline)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(confirmed
                            ? 'Email confirmed'
                            : 'Confirm your email',
                          style: const TextStyle(fontSize: 20,
                              fontWeight: FontWeight.w900)),
                        Text(confirmed
                            ? 'Welcome to MiddleSchools.'
                            : 'Enter the 6-digit code from your email.',
                          style: const TextStyle(color: MsColors.muted)),
                      ])),
                  ]),
                  const SizedBox(height: 18),
                  if (confirmed)
                    const Text(
                      'Your email address is confirmed. Your account is '
                      'fully ready for school.',
                      style: TextStyle(fontSize: 15.5, height: 1.45))
                  else ...[
                    const Text(
                      'We sent a 6-digit confirmation code to your '
                      'email from our no-reply address. Type the '
                      'code below to confirm your email. The code '
                      'expires in 30 minutes.',
                      style: TextStyle(fontSize: 15.5, height: 1.45)),
                    const SizedBox(height: 14),
                    TextField(controller: emailCtl,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      decoration: InputDecoration(
                        hintText: 'you@example.com',
                        prefixIcon: const Icon(ExpoIcons.mail_outline,
                            size: 22, color: MsColors.black),
                        filled: true, fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide:
                              const BorderSide(color: MsColors.line)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide:
                              const BorderSide(color: MsColors.line)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                              color: MsColors.black, width: 1.6)))),
                    const SizedBox(height: 14),
                    TextField(controller: codeCtl,
                      keyboardType: TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      maxLength: 6,
                      style: const TextStyle(fontSize: 22,
                          fontWeight: FontWeight.w900, letterSpacing: 6),
                      textAlign: TextAlign.center,
                      decoration: InputDecoration(
                        hintText: '123456',
                        counterText: '',
                        filled: true, fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 18),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide:
                              const BorderSide(color: MsColors.line)),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide:
                              const BorderSide(color: MsColors.line)),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                              color: MsColors.black, width: 1.6)))),
                    const SizedBox(height: 14),
                    SizedBox(width: double.infinity, child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: MsColors.black,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 17),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18))),
                      onPressed: working ? null : _confirm,
                      child: Text(working
                          ? 'Please wait...'
                          : 'Confirm email',
                        style: const TextStyle(fontSize: 17,
                            fontWeight: FontWeight.w900)))),
                    const SizedBox(height: 10),
                    SizedBox(width: double.infinity, child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: MsColors.black,
                        side: const BorderSide(color: MsColors.black,
                            width: 1.4),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18))),
                      onPressed: working ? null : _resend,
                      child: const Text('Resend code',
                        style: TextStyle(fontSize: 16,
                            fontWeight: FontWeight.w900)))),
                    const SizedBox(height: 10),
                    const Text(
                      'Check your inbox and spam folder. You can keep '
                      'using MiddleSchools while you confirm.',
                      style: TextStyle(color: MsColors.muted, fontSize: 13.5)),
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDECEC),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: MsColors.red)),
                      child: Text(error!,
                        style: const TextStyle(fontSize: 14.5, height: 1.4))),
                  ],
                ])),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: confirmed ? MsColors.black : Colors.white,
                foregroundColor: confirmed ? Colors.white : MsColors.black,
                side: confirmed
                    ? null
                    : const BorderSide(color: MsColors.black, width: 1.6),
                padding: const EdgeInsets.symmetric(vertical: 17),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18))),
              onPressed: _continue,
              child: Text(confirmed
                  ? 'Continue to MiddleSchools'
                  : 'Continue for now',
                style: const TextStyle(fontSize: 17,
                    fontWeight: FontWeight.w900)))),
            const SizedBox(height: 30),
            const MsArcs(height: 72),
          ])),
      ])));
}
