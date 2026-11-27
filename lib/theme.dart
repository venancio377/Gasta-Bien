import 'package:flutter/material.dart';

/// Paleta tomada del boceto de la pantalla de bienvenida.
class Paleta {
  static const Color azulClaro = Color(0xFFA9C9EE);
  static const Color azulMedio = Color(0xFF5B8FC9);
  static const Color azulOscuro = Color(0xFF2F6DB5);
  static const Color azulTexto = Color(0xFF1F4E8C);
  static const Color fondo = Color(0xFFF3F7FC);
  static const Color verde = Color(0xFF2E9E6B);
  static const Color rojo = Color(0xFFD64545);
  static const Color ambar = Color(0xFFE0A21B);
}

const LinearGradient degradadoAzul = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Paleta.azulClaro, Paleta.azulMedio, Paleta.azulOscuro],
);

/// Formatea centavos como pesos: $1,250.50 (usa solo enteros).
String pesos(int centavos) {
  final negativo = centavos < 0;
  final abs = centavos.abs();
  final entero = (abs ~/ 100).toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (m) => ',',
      );
  final dec = (abs % 100).toString().padLeft(2, '0');
  return '${negativo ? '-' : ''}\$$entero.$dec';
}

/// Fecha corta: 25/11/2026
String fechaCorta(DateTime f) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(f.day)}/${dos(f.month)}/${f.year}';
}

/// Rango de una semana: 23/11 - 29/11/2026
String rangoSemana(DateTime inicio, DateTime fin) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(inicio.day)}/${dos(inicio.month)} - ${fechaCorta(fin)}';
}
