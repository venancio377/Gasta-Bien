import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/comunes.dart';

/// Recuperar acceso: Supabase envía un correo para restablecer la
/// contraseña (resetPasswordForEmail).
class RecoverScreen extends StatefulWidget {
  const RecoverScreen({super.key, this.correo = ''});

  final String correo;

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _correo = TextEditingController(text: widget.correo);
  bool _cargando = false;
  bool _enviado = false;

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _cargando = true);
    final ok = await estado.recuperarAcceso(_correo.text);
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _enviado = ok;
    });
    if (!ok) {
      mostrarMensaje(context, estado.ultimoError ?? 'No se pudo enviar.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return FondoDegradado(
      titulo: 'Recuperar acceso',
      subtitulo: _enviado
          ? 'Listo. Si existe una cuenta con ${_correo.text.trim()}, te llegará un correo con un enlace para crear una contraseña nueva. Revisa también la carpeta de spam.'
          : 'Escribe el correo de tu cuenta y te enviamos un enlace para crear una contraseña nueva.',
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            TextFormField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              decoration: decoracionCampo('Correo', icono: Icons.mail_outline),
              validator: (v) {
                final t = v?.trim() ?? '';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) {
                  return 'Escribe un correo válido';
                }
                return null;
              },
            ),
            const SizedBox(height: 26),
            _cargando
                ? const CircularProgressIndicator(color: Colors.white)
                : BotonBlanco(
                    texto: _enviado ? 'Enviar otra vez' : 'Enviar enlace',
                    onPressed: _enviar,
                  ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              child: const Text('Volver a iniciar sesión'),
            ),
          ],
        ),
      ),
    );
  }
}
