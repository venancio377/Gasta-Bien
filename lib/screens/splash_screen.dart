import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import 'login_screen.dart';
import 'welcome_screen.dart';

/// Pantalla de arranque: muestra el nombre de la app y continúa a Inicio
/// si hay una sesión válida de Supabase (o a Configuración si falta el
/// presupuesto), o a Bienvenida si no la hay.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.duracion = const Duration(seconds: 2)});

  final Duration duracion;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.duracion, _continuar);
  }

  Future<void> _continuar() async {
    if (!mounted) return;
    final acceso = estado.haySesion ? await estado.cargar() : Acceso.sinSesion;
    if (!mounted) return;
    if (acceso == Acceso.inicio || acceso == Acceso.configuracion) {
      irSegunAcceso(context, acceso);
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const WelcomeScreen()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(gradient: degradadoAzul),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.account_balance_wallet_outlined,
                size: 84, color: Colors.white),
            SizedBox(height: 16),
            Text(
              'GASTA BIEN',
              style: TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Tu semana, bajo control',
              style: TextStyle(color: Colors.white70, fontSize: 15),
            ),
            SizedBox(height: 32),
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
