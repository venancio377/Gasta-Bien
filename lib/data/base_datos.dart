/// Acceso de bajo nivel a la base de datos y a la autenticación.
///
/// La app usa [SupabaseBaseDatos] (lib/data/supabase_base_datos.dart).
/// Las pruebas usan un fake en memoria (test/fakes/base_datos_fake.dart),
/// así que no necesitan internet.
///
/// Todas las operaciones lanzan [ErrorDatos] con un mensaje en español
/// cuando algo falla.
abstract class BaseDatos {
  /// Id del usuario con sesión, o null si no hay sesión.
  String? get usuarioId;

  /// Correo del usuario con sesión.
  String? get correo;

  /// Crea la cuenta. Devuelve true si quedó con la sesión iniciada; false si
  /// Supabase pide confirmar el correo antes de entrar.
  Future<bool> registrar({
    required String correo,
    required String contrasena,
    required Map<String, dynamic> datos,
  });

  Future<void> iniciarSesion(String correo, String contrasena);

  Future<void> cerrarSesion();

  /// Envía el correo para restablecer la contraseña.
  Future<void> recuperarAcceso(String correo);

  /// Filas de una tabla que el usuario puede ver (RLS).
  Future<List<Map<String, dynamic>>> leer(String tabla);

  /// Inserta filas y devuelve las filas guardadas (con su id), en el mismo
  /// orden.
  Future<List<Map<String, dynamic>>> insertar(
      String tabla, List<Map<String, dynamic>> filas);

  Future<void> actualizar(
      String tabla, String id, Map<String, dynamic> cambios);

  Future<void> borrar(String tabla, String id);

  /// Inserta o actualiza según las columnas de [conflicto].
  Future<void> upsert(
      String tabla, List<Map<String, dynamic>> filas, String conflicto);

  /// Llama una función SQL (rpc).
  Future<dynamic> rpc(String funcion, Map<String, dynamic> parametros);
}

/// Error de datos o de red, con un mensaje listo para mostrar.
class ErrorDatos implements Exception {
  const ErrorDatos(this.mensaje, {this.sinConexion = false});

  final String mensaje;

  /// True si el problema fue la red (no se pudo hablar con el servidor).
  final bool sinConexion;

  static const conexion = ErrorDatos(
    'No hay conexión con el servidor. Revisa tu internet e intenta de nuevo.',
    sinConexion: true,
  );

  @override
  String toString() => mensaje;
}
