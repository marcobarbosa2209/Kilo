import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/sync/data/sync_service.dart';

enum _Mode { signIn, create }

/// Email and password: sign in, or create an account. Resolves true once
/// signed in. [restore] waits for the first pull (a fresh install) before
/// closing; otherwise the sync runs in the background.
Future<bool> showSignInSheet(
  BuildContext context, {
  bool restore = false,
}) async {
  final signedIn = await showKSheet<bool>(
    context: context,
    title: restore ? 'Restore a backup' : 'Sign in with email',
    subtitle: restore
        ? 'Sign in to the account you backed up to.'
        : 'Your data stays on this iPhone. Signing in adds a backup and sync.',
    builder: (ctx) => _SignInForm(restore: restore),
  );
  return signedIn == true;
}

class _SignInForm extends StatefulWidget {
  final bool restore;
  const _SignInForm({required this.restore});

  @override
  State<_SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<_SignInForm> {
  final _service = locator<SyncService>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  bool _show = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _error = 'Enter a valid email.');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'Use at least 6 characters for the password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = _mode == _Mode.signIn
        ? await _service.signIn(email, password)
        : await _service.signUp(email, password);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    if (widget.restore) {
      await _service.restore();
    } else {
      _service.syncNow();
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final create = _mode == _Mode.create;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        KSegmented<_Mode>(
          options: const [(_Mode.signIn, 'Sign in'), (_Mode.create, 'Create')],
          selected: _mode,
          semanticsId: 'sign-in-mode',
          onChanged: (m) => setState(() {
            _mode = m;
            _error = null;
          }),
        ),
        const SizedBox(height: KSpace.s4),
        KField(
          label: 'Email',
          controller: _email,
          hint: 'you@example.com',
          keyboardType: TextInputType.emailAddress,
          textCapitalization: TextCapitalization.none,
          textInputAction: TextInputAction.next,
          semanticsId: 'sign-in-email',
        ),
        const SizedBox(height: KSpace.s4),
        _PasswordField(
          controller: _password,
          show: _show,
          onToggle: () => setState(() => _show = !_show),
          onSubmitted: _busy ? null : _submit,
        ),
        if (_error != null) ...[
          const SizedBox(height: KSpace.s3),
          Text(_error!, style: KType.caption.copyWith(color: k.over)),
        ],
        const SizedBox(height: KSpace.s5),
        KButton(
          _busy
              ? (create ? 'Creating account' : 'Signing in')
              : (create ? 'Create account' : 'Sign in'),
          block: true,
          semanticsId: 'sign-in-submit',
          onPressed: _busy ? null : _submit,
        ),
      ],
    );
  }
}

/// A [KField] look-alike with the text hidden. `KField` has no obscure
/// option and the design system is not edited from a feature.
class _PasswordField extends StatelessWidget {
  final TextEditingController controller;
  final bool show;
  final VoidCallback onToggle;
  final VoidCallback? onSubmitted;

  const _PasswordField({
    required this.controller,
    required this.show,
    required this.onToggle,
    required this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Password', style: KType.label.copyWith(color: k.ink2)),
        const SizedBox(height: KSpace.s2),
        Container(
          height: KSize.controlH,
          padding: const EdgeInsets.only(left: KSpace.s4, right: 4),
          decoration: BoxDecoration(
            color: k.bgSunken,
            borderRadius: BorderRadius.circular(KRadius.md),
            border: Border.all(color: k.lineControl, width: KLayout.hairline),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  identifier: 'sign-in-password',
                  child: TextField(
                    controller: controller,
                    obscureText: !show,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: KType.body.copyWith(color: k.ink),
                    cursorColor: k.accent,
                    textInputAction: TextInputAction.done,
                    onSubmitted: onSubmitted == null
                        ? null
                        : (_) => onSubmitted!(),
                    decoration:
                        InputDecoration.collapsed(
                          hintText: 'At least 6 characters',
                          hintStyle: KType.body.copyWith(color: k.ink3),
                        ).copyWith(
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                  ),
                ),
              ),
              Semantics(
                button: true,
                label: show ? 'Hide password' : 'Show password',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onToggle,
                  child: SizedBox(
                    width: KSize.tapMin,
                    height: KSize.tapMin,
                    child: Icon(
                      show ? KIcons.eyeSlash : KIcons.eye,
                      size: 20,
                      color: k.ink2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
