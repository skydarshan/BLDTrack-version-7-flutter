import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/config/api_config.dart';
import '../../../core/ui/legal_links.dart';
import '../../../core/config/staging_api_resolver.dart';
import '../../../core/org/org_modules.dart';
import '../../../core/utils/form_validators.dart';
import '../../../core/widgets/motion.dart';
import '../../pms/widgets/pms_widgets.dart';
import '../../org/org_session.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _apiError;
  AutovalidateMode _autoValidate = AutovalidateMode.disabled;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _apiError = null);
    if (!(_formKey.currentState?.validate() ?? false)) {
      setState(() => _autoValidate = AutovalidateMode.always);
      return;
    }

    final auth = context.read<AuthProvider>();
    var ok = await auth.login(
      email: _emailController.text,
      password: _passwordController.text,
    );
    if (!ok && ApiConfig.isLocalStaging) {
      await StagingApiResolver.rediscover();
      if (mounted) {
        ok = await auth.login(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    }

    if (!mounted) return;

    if (ok) {
      final org = context.read<OrgSession>();
      try {
        await auth.refreshMe();
        var loaded = await org.refresh();
        if (!loaded || org.organization == null) {
          loaded = await org.refresh();
        }
      } catch (_) {}
      if (!mounted) return;
      if (org.organization == null) {
        setState(() => _apiError =
            'Signed in but organization could not load. Check network and try again.');
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Welcome back')));
      context.go(
        postAuthLandingPath(
          organization: org.organization,
          preferredWorkspace: org.workspace,
          accessibleWorkspaces: org.accessibleWorkspaces,
        ),
      );
    } else {
      final msg = auth.error ?? 'Login failed. Check your email and password.';
      setState(() => _apiError = msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return AuthScaffold(
      animateEntrance: true,
      title: 'Sign in',
      subtitle: 'Use your organization admin or user account.',
      footer: const AuthLegalFooter(),
      child: Form(
        key: _formKey,
        autovalidateMode: _autoValidate,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_apiError != null) ...[
              SoftAppear(
                child: ValidationSummaryBanner(messages: [_apiError!]),
              ),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'you@company.com',
              ),
              validator: FormValidators.email,
              onChanged: (_) {
                if (_apiError != null) setState(() => _apiError = null);
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: PressScale(
                  child: IconButton(
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              validator: FormValidators.password,
              onChanged: (_) {
                if (_apiError != null) setState(() => _apiError = null);
              },
            ),
            const SizedBox(height: 12),
            PressScale(
              enabled: !auth.isBusy,
              child: LoadingButton(
                label: 'Sign in',
                loading: auth.isBusy,
                onPressed: _submit,
              ),
            ),
            const SizedBox(height: 8),
            PressScale(
              enabled: !auth.isBusy,
              child: TextButton(
                onPressed: auth.isBusy ? null : () => context.go('/register'),
                child: const Text('Create an organization'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}