import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../domain/entities/user_profile.dart';
import '../controllers/auth_controller.dart';
import '../controllers/parking_controller.dart';
import '../routes.dart';
import '../widgets/common.dart';
import 'shell_screen.dart';

/// Decide qué mostrar según la sesión: carga, login o la app.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _started = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthController>();
    switch (auth.status) {
      case AuthStatus.unknown:
        return const _Splash();
      case AuthStatus.signedOut:
        _started = false;
        return const LoginScreen();
      case AuthStatus.signedIn:
        if (!_started) {
          _started = true;
          // Carga los datos del alumno en cuanto entra.
          WidgetsBinding.instance.addPostFrameCallback(
              (_) => context.read<ParkingController>().start());
        }
        return const ShellScreen();
    }
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.orangeGradient),
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/images/logo.png', width: 120, height: 120),
          const SizedBox(height: 24),
          const CircularProgressIndicator.adaptive(
              valueColor: AlwaysStoppedAnimation(Colors.white)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Login
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _hide = true;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await context.read<AuthController>().login(institutionalEmail(_email.text), _password.text);
      HapticFeedback.mediumImpact();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SingleChildScrollView(
        child: Column(children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppColors.orangeGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
            padding: EdgeInsets.fromLTRB(24, MediaQuery.of(context).padding.top + 40, 24, 40),
            child: Column(children: [
              Image.asset('assets/images/logo.png', width: 96, height: 96),
              const SizedBox(height: 16),
              Text('ParkMayab', style: AppText.slab(size: 34, color: Colors.white)),
              const SizedBox(height: 4),
              const Text('Estacionamiento Universidad Anáhuac Mayab',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 15)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: SoftCard(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Inicia sesión', style: AppText.slab(size: 22)),
                    const SizedBox(height: 20),
                    InstitutionalEmailField(controller: _email),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _password,
                      obscureText: _hide,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: () => setState(() => _hide = !_hide),
                          icon: Icon(_hide ? Icons.visibility : Icons.visibility_off),
                        ),
                      ),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Escribe tu contraseña' : null,
                    ),
                    const SizedBox(height: 22),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2.5, color: Colors.white))
                          : const Text('Entrar'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => Navigator.pushNamed(context, AppRoutes.register),
                      child: const Text('¿No tienes cuenta? Regístrate'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Cuenta de prueba: usuario demo · contraseña ParkMayab2026',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.grey, fontSize: 13),
            ),
          ),
          const SizedBox(height: 32),
        ]),
      ),
    );
  }
}

// --------------------------------------------------------------- Registro
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _studentId = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _acceptRules = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _studentId, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_acceptRules) {
      showSnack(context, 'Debes aceptar el reglamento del estacionamiento.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AuthController>().register(RegisterRequest(
            name: _name.text,
            studentId: _studentId.text,
            email: institutionalEmail(_email.text),
            password: _password.text,
          ));
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppColors.black,
        title: const Text('Crear cuenta'),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
          children: [
            Text('Tus datos de alumno', style: AppText.slab(size: 20)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                  labelText: 'Nombre completo', prefixIcon: Icon(Icons.person_outline)),
              validator: (v) =>
                  (v == null || v.trim().length < 3) ? 'Escribe tu nombre completo' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _studentId,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 12,
              decoration: const InputDecoration(
                  labelText: 'ID / Matrícula',
                  prefixIcon: Icon(Icons.badge_outlined),
                  counterText: ''),
              validator: (v) =>
                  (v == null || v.length < 5) ? 'La matrícula tiene al menos 5 dígitos' : null,
            ),
            const SizedBox(height: 14),
            InstitutionalEmailField(controller: _email),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Contraseña', prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) =>
                  (v == null || v.length < 8) ? 'Mínimo 8 caracteres' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _confirm,
              obscureText: true,
              decoration: const InputDecoration(
                  labelText: 'Confirma tu contraseña', prefixIcon: Icon(Icons.lock_outline)),
              validator: (v) => v != _password.text ? 'Las contraseñas no coinciden' : null,
            ),
            const SizedBox(height: 10),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              activeTrackColor: AppColors.orange,
              value: _acceptRules,
              onChanged: (v) => setState(() => _acceptRules = v),
              title: const Text('Acepto el reglamento del estacionamiento'),
              subtitle: const Text('Reservas de 15 minutos y un solo cajón a la vez.'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : const Text('Crear cuenta'),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------ Correo institucional
const _domain = '@anahuac.mx';

/// Arma el correo completo a partir del usuario que escribió el alumno.
String institutionalEmail(String user) => '${user.trim().toLowerCase()}$_domain';

/// Campo de correo donde el alumno escribe solo su usuario; el dominio
/// @anahuac.mx ya viene fijo. Si escribe la @ o el dominio, el error aparece
/// de inmediato (sin esperar a presionar el botón).
class InstitutionalEmailField extends StatelessWidget {
  const InstitutionalEmailField({super.key, required this.controller});
  final TextEditingController controller;

  static final _valid = RegExp(r'^[a-zA-Z0-9._-]+$');

  static String? validate(String? v) {
    final user = (v ?? '').trim();
    if (user.isEmpty) return 'Escribe tu usuario institucional';
    if (user.contains('@') || user.toLowerCase().contains('anahuac')) {
      return 'Escribe solo tu usuario: el @anahuac.mx ya está incluido';
    }
    if (!_valid.hasMatch(user)) return 'Usa solo letras, números, punto o guion';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      autocorrect: false,
      textInputAction: TextInputAction.next,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: const InputDecoration(
        labelText: 'Correo institucional',
        hintText: 'tu.usuario',
        prefixIcon: Icon(Icons.alternate_email),
        suffixText: _domain,
        suffixStyle: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink),
        errorMaxLines: 2,
      ),
      validator: validate,
    );
  }
}
