import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';

/// Llaves de Supabase. No están en el código: se pasan al compilar con
///   flutter run --dart-define-from-file=env.json
/// (env.json está en .gitignore; ver env.example.json y el README).
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final problema = revisarLlaves(supabaseUrl, supabaseAnonKey);
  if (problema != null) {
    runApp(PantallaSinConfiguracion(mensaje: problema));
    return;
  }
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  runApp(const GastaBienApp());
}

/// Revisa que las llaves existan y que NO sea una llave secreta. La app
/// solo debe llevar la llave pública (anon o publishable).
String? revisarLlaves(String url, String llave) {
  if (url.isEmpty || llave.isEmpty) {
    return 'Faltan SUPABASE_URL y SUPABASE_ANON_KEY.\n\n'
        'Ejecuta la app con:\n'
        'flutter run --dart-define-from-file=env.json';
  }
  if (!url.startsWith('https://')) {
    return 'SUPABASE_URL debe empezar con https://';
  }
  final rol = _rolDeJwt(llave);
  if (llave.startsWith('sb_secret_') || rol == 'service_role') {
    return 'La llave configurada es SECRETA (service_role). '
        'Nunca la pongas en la app: usa la llave pública (anon / publishable).';
  }
  // Una llave pública es "sb_publishable_..." o un JWT con role anon.
  if (!llave.startsWith('sb_publishable_') && rol != 'anon') {
    return 'SUPABASE_ANON_KEY no parece una llave pública de Supabase. '
        'Cópiala completa desde Project Settings > API Keys '
        '(empieza con sb_publishable_ o con eyJ).';
  }
  return null;
}

String? _rolDeJwt(String llave) {
  final partes = llave.split('.');
  if (partes.length != 3) return null;
  try {
    final datos = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
    return (datos as Map)['role'] as String?;
  } catch (_) {
    return null;
  }
}

/// Muestra los avisos de AppState (errores de red, guardados fallidos).
final avisos = GlobalKey<ScaffoldMessengerState>();

/// Aplicación raíz.
class GastaBienApp extends StatelessWidget {
  const GastaBienApp(
      {super.key, this.duracionSplash = const Duration(seconds: 2)});

  /// Cuánto dura la pantalla de arranque (las pruebas la acortan).
  final Duration duracionSplash;

  @override
  Widget build(BuildContext context) {
    estado.alAvisar = (mensaje) => avisos.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(mensaje),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ));
    return MaterialApp(
      title: 'Gasta Bien',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: avisos,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Paleta.azulOscuro,
        scaffoldBackgroundColor: Paleta.fondo,
      ),
      home: SplashScreen(duracion: duracionSplash),
    );
  }
}

/// Se muestra si la app se compiló sin llaves o con una llave insegura.
class PantallaSinConfiguracion extends StatelessWidget {
  const PantallaSinConfiguracion({super.key, required this.mensaje});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.key_off, size: 64, color: Paleta.rojo),
                const SizedBox(height: 16),
                const Text('Configuración de Supabase incompleta',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Text(mensaje, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
