import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Copia local de los últimos datos cargados, para poder consultarlos sin
/// conexión. Solo lectura: sin conexión la app no guarda cambios.
abstract class CacheLocal {
  Future<Map<String, dynamic>?> leer(String usuarioId);
  Future<void> guardar(String usuarioId, Map<String, dynamic> datos);
  Future<void> borrar();
}

/// Guarda la copia en el teléfono con shared_preferences.
class CachePreferencias implements CacheLocal {
  static const _clave = 'gasta_bien_cache';

  @override
  Future<Map<String, dynamic>?> leer(String usuarioId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final texto = p.getString(_clave);
      if (texto == null) return null;
      final datos = jsonDecode(texto) as Map<String, dynamic>;
      // Nunca se muestran datos guardados de otra cuenta.
      if (datos['usuario_id'] != usuarioId) return null;
      return datos;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> guardar(String usuarioId, Map<String, dynamic> datos) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(
          _clave, jsonEncode({...datos, 'usuario_id': usuarioId}));
    } catch (_) {
      // La caché es opcional: si falla, la app sigue funcionando.
    }
  }

  @override
  Future<void> borrar() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove(_clave);
    } catch (_) {}
  }
}

/// Caché en memoria (para pruebas).
class CacheMemoria implements CacheLocal {
  Map<String, dynamic>? _datos;

  @override
  Future<Map<String, dynamic>?> leer(String usuarioId) async =>
      _datos?['usuario_id'] == usuarioId ? _datos : null;

  @override
  Future<void> guardar(String usuarioId, Map<String, dynamic> datos) async {
    _datos = jsonDecode(jsonEncode({...datos, 'usuario_id': usuarioId}))
        as Map<String, dynamic>;
  }

  @override
  Future<void> borrar() async => _datos = null;
}
