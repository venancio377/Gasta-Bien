import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/comunes.dart';
import 'home_screen.dart';
import 'recover_screen.dart';
import 'register_screen.dart';
import 'setup_screen.dart';

/// Lleva a Inicio o a Configuración según el resultado de entrar.
void irSegunAcceso(BuildContext context, Acceso acceso) {
  final Widget? destino = switch (acceso) {
    Acceso.inicio => const HomeScreen(),
    Acceso.configuracion => const SetupScreen(),
    _ => null,
  };
  if (destino == null) return;
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute(builder: (_) => destino),
    (ruta) => false,
  );
}

/// Inicio de sesión con Supabase Auth (correo y contraseña).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.aviso});

  /// Mensaje opcional al llegar (por ejemplo, "confirma tu correo").
  final String? aviso;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _contrasena = TextEditingController();
  bool _ocultar = true;
  bool _cargando = false;

  @override
  void dispose() {
    _correo.dispose();
    _contrasena.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _cargando = true);
    final acceso = await estado.iniciarSesion(_correo.text, _contrasena.text);
    if (!mounted) return;
    setState(() => _cargando = false);
    if (acceso == Acceso.error) {
      mostrarMensaje(
          context, estado.ultimoError ?? 'No se pudo iniciar sesión.');
      return;
    }
    irSegunAcceso(context, acceso);
  }

  @override
  Widget build(BuildContext context) {
    return FondoDegradado(
      titulo: 'Bienvenido de vuelta',
      subtitulo: widget.aviso ?? 'Entra para ver cuánto te queda esta semana.',
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: decoracionCampo('Correo', icono: Icons.mail_outline),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Escribe tu correo' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _contrasena,
              obscureText: _ocultar,
              autofillHints: const [AutofillHints.password],
              decoration:
                  decoracionCampo('Contraseña', icono: Icons.lock_outline)
                      .copyWith(
                suffixIcon: IconButton(
                  icon:
                      Icon(_ocultar ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _ocultar = !_ocultar),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Escribe tu contraseña' : null,
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RecoverScreen(correo: _correo.text.trim()),
                  ),
                ),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            ),
            const SizedBox(height: 12),
            _cargando
                ? const CircularProgressIndicator(color: Colors.white)
                : BotonBlanco(texto: 'Iniciar sesión', onPressed: _entrar),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => const RegisterScreen()),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.9),
                ),
                child: const Text('¿No tienes cuenta? · Regístrate'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
