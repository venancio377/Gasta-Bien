import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'base_datos.dart';

/// [BaseDatos] real contra Supabase. Usa solo la llave pública (anon /
/// publishable): lo que cada usuario puede ver o cambiar lo decide RLS.
class SupabaseBaseDatos implements BaseDatos {
  SupabaseBaseDatos({SupabaseClient? cliente}) : _cliente = cliente;

  final SupabaseClient? _cliente;

  /// El cliente se pide hasta que se usa, para no exigir Supabase
  /// inicializado al crear el objeto.
  SupabaseClient get _c => _cliente ?? Supabase.instance.client;

  static const _espera = Duration(seconds: 20);

  @override
  String? get usuarioId => _c.auth.currentUser?.id;

  @override
  String? get correo => _c.auth.currentUser?.email;

  /// Ejecuta una llamada y convierte cualquier falla en [ErrorDatos].
  Future<T> _llamar<T>(Future<T> Function() accion) async {
    try {
      return await accion().timeout(_espera);
    } on ErrorDatos {
      rethrow;
    } on AuthException catch (e) {
      throw traducirErrorAuth(e);
    } on PostgrestException catch (e) {
      throw traducirErrorPostgrest(e);
    } on TimeoutException {
      throw ErrorDatos.conexion;
    } catch (e) {
      if (esErrorDeRed(e)) throw ErrorDatos.conexion;
      throw ErrorDatos('Ocurrió un error inesperado: $e');
    }
  }

  @override
  Future<bool> registrar({
    required String correo,
    required String contrasena,
    required Map<String, dynamic> datos,
  }) {
    return _llamar(() async {
      final r = await _c.auth
          .signUp(email: correo, password: contrasena, data: datos);
      // Si el correo ya existe y la confirmación está activa, Supabase
      // responde sin error pero con un usuario sin identidades.
      if (r.user != null && (r.user!.identities?.isEmpty ?? false)) {
        throw const ErrorDatos('Ya existe una cuenta con ese correo.');
      }
      return r.session != null;
    });
  }

  @override
  Future<void> iniciarSesion(String correo, String contrasena) {
    return _llamar(
        () => _c.auth.signInWithPassword(email: correo, password: contrasena));
  }

  @override
  Future<void> cerrarSesion() => _llamar(() => _c.auth.signOut());

  @override
  Future<void> recuperarAcceso(String correo) =>
      _llamar(() => _c.auth.resetPasswordForEmail(correo));

  @override
  Future<List<Map<String, dynamic>>> leer(String tabla) {
    return _llamar(() async {
      final filas = await _c.from(tabla).select();
      return [for (final f in filas) Map<String, dynamic>.from(f)];
    });
  }

  @override
  Future<List<Map<String, dynamic>>> insertar(
      String tabla, List<Map<String, dynamic>> filas) {
    return _llamar(() async {
      final r = await _c.from(tabla).insert(filas).select();
      return [for (final f in r) Map<String, dynamic>.from(f)];
    });
  }

  @override
  Future<void> actualizar(
      String tabla, String id, Map<String, dynamic> cambios) {
    return _llamar(() async {
      final r = await _c.from(tabla).update(cambios).eq('id', id).select('id');
      if (r.isEmpty) throw const ErrorDatos(_noEncontrado);
    });
  }

  @override
  Future<void> borrar(String tabla, String id) {
    return _llamar(() async {
      final r = await _c.from(tabla).delete().eq('id', id).select('id');
      if (r.isEmpty) throw const ErrorDatos(_noEncontrado);
    });
  }

  @override
  Future<void> upsert(
      String tabla, List<Map<String, dynamic>> filas, String conflicto) {
    return _llamar(() => _c.from(tabla).upsert(filas, onConflict: conflicto));
  }

  @override
  Future<dynamic> rpc(String funcion, Map<String, dynamic> parametros) {
    return _llamar(() => _c.rpc(funcion, params: parametros));
  }
}

const _noEncontrado =
    'No se encontró el registro o no tienes permiso para cambiarlo.';

/// True si el error viene de la red (sin internet, DNS, conexión cortada).
bool esErrorDeRed(Object e) {
  if (e is AuthRetryableFetchException) return true;
  final t = e.toString();
  return t.contains('SocketException') ||
      t.contains('ClientException') ||
      t.contains('Failed host lookup') ||
      t.contains('Connection refused') ||
      t.contains('Connection closed') ||
      t.contains('XMLHttpRequest error') ||
      t.contains('HandshakeException');
}

/// Mensajes de Supabase Auth en español.
ErrorDatos traducirErrorAuth(AuthException e) {
  if (e is AuthRetryableFetchException) return ErrorDatos.conexion;
  final codigo = e.code ?? '';
  final m = e.message.toLowerCase();
  if (codigo == 'invalid_credentials' || m.contains('invalid login')) {
    return const ErrorDatos('Correo o contraseña incorrectos.');
  }
  if (codigo == 'email_not_confirmed' || m.contains('not confirmed')) {
    return const ErrorDatos(
        'Primero confirma tu correo con el enlace que te enviamos.');
  }
  if (codigo == 'user_already_exists' ||
      codigo == 'email_exists' ||
      m.contains('already registered')) {
    return const ErrorDatos('Ya existe una cuenta con ese correo.');
  }
  if (codigo == 'weak_password' || m.contains('password should')) {
    return const ErrorDatos(
        'La contraseña es muy débil. Usa al menos 6 caracteres.');
  }
  if (codigo == 'email_address_invalid' || m.contains('invalid email')) {
    return const ErrorDatos('El correo no es válido.');
  }
  if (e.statusCode == '429' ||
      codigo.contains('rate_limit') ||
      m.contains('rate limit')) {
    return const ErrorDatos(
        'Demasiados intentos. Espera unos minutos y vuelve a probar.');
  }
  if (codigo == 'session_not_found' || codigo == 'refresh_token_not_found') {
    return const ErrorDatos('Tu sesión expiró. Inicia sesión otra vez.');
  }
  return ErrorDatos('No se pudo completar el acceso: ${e.message}');
}

/// Mensajes de la base de datos en español.
ErrorDatos traducirErrorPostgrest(PostgrestException e) {
  if (e.message.contains('SEMANA_CERRADA')) {
    return const ErrorDatos('Esa semana está cerrada y es de solo consulta.');
  }
  switch (e.code) {
    case '23505':
      return const ErrorDatos('Ya existe un registro con ese nombre.');
    case '23503':
      return const ErrorDatos(
          'No se puede borrar porque tiene gastos o actividades asociados.');
    case '23514':
      return const ErrorDatos(
          'Algún dato no es válido (un monto en cero o un texto muy largo).');
    case '42501':
      return const ErrorDatos('No tienes permiso para hacer esto.');
    case 'PGRST301':
    case 'PGRST303':
      return const ErrorDatos('Tu sesión expiró. Inicia sesión otra vez.');
    case 'P0002':
      return ErrorDatos(e.message);
  }
  return ErrorDatos('No se pudo guardar: ${e.message}');
}
