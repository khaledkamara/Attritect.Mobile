import 'package:flutter/material.dart';

import '../data/api_source.dart';
import '../format/crud_text.dart';

/// Shows [child] to signed-in people and the sign-in page to everyone else.
class CrudSignInGate extends StatefulWidget {
  const CrudSignInGate({super.key, required this.source, required this.child});

  final ApiSource source;
  final Widget child;

  @override
  State<CrudSignInGate> createState() => _CrudSignInGateState();
}

class _CrudSignInGateState extends State<CrudSignInGate> {
  @override
  void initState() {
    super.initState();
    widget.source.auth.addListener(_changed);
  }

  @override
  void dispose() {
    widget.source.auth.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    // Signed out (or the token expired) on an inner page: nothing of the last person stays open.
    if (!widget.source.auth.signedIn) Navigator.of(context).popUntil((route) => route.isFirst);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => widget.source.auth.signedIn ? widget.child : _SignIn(widget.source);
}

class _SignIn extends StatefulWidget {
  const _SignIn(this.source);

  final ApiSource source;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _user = TextEditingController(), _password = TextEditingController(), _code = TextEditingController();
  bool _busy = false;
  String? _problem;

  @override
  void dispose() {
    _user.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final auth = widget.source.auth, asked = auth.needsCode;
    setState(() {
      _busy = true;
      _problem = null;
    });
    final status = await auth.signIn(_user.text.trim(), _password.text, latinDigits(_code.text.trim()));
    if (!mounted || status == 200) return;
    setState(() {
      _busy = false;
      _problem = status == 0
          ? 'Offline'
          : status == 429 || status >= 500
              ? 'Busy'
          : auth.needsCode && !asked
              ? null // the code is asked for now: nothing is wrong yet
              : 'Sign in failed';
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.source.text;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 16,
                  children: [
                    Text(t('Sign in title'), style: Theme.of(context).textTheme.headlineMedium),
                    if (_problem != null)
                      Semantics(liveRegion: true, child: Text(t(_problem!), style: TextStyle(color: Theme.of(context).colorScheme.error))),
                    TextField(
                      controller: _user,
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(labelText: t('Username'), border: const OutlineInputBorder()),
                    ),
                    TextField(
                      controller: _password,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      onSubmitted: _busy ? null : (_) => _submit(),
                      decoration: InputDecoration(labelText: t('Password'), border: const OutlineInputBorder()),
                    ),
                    if (widget.source.auth.needsCode)
                      TextField(
                        controller: _code,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        onSubmitted: _busy ? null : (_) => _submit(),
                        decoration: InputDecoration(labelText: t('Sign-in code'), border: const OutlineInputBorder()),
                      ),
                    FilledButton(onPressed: _busy ? null : _submit, child: Text(t(_busy ? 'Signing in' : 'Sign in'))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
