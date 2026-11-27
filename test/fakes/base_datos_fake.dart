import 'package:gasta_bien/data/base_datos.dart';
import 'package:gasta_bien/data/repositorio.dart';

/// Base de datos falsa en memoria: imita a Supabase sin internet.
///
/// Reproduce lo importante del esquema real (supabase/schema.sql):
/// - cada usuario solo ve sus filas (como RLS),
/// - gastos y actividades de una semana CERRADA no se pueden cambiar,
/// - nombre de categoría único por usuario,
/// - una categoría con gastos no se puede borrar,
/// - las funciones cerrar_semana, mover_semana, reasignar_categoria y
///   eliminar_mi_cuenta.
/// Además permite simular fallas de red con [sinRed] o [fallarEn].
class BaseDatosFake implements BaseDatos {
  /// Usuarios de Auth: correo -> (id, contraseña). La contraseña solo vive
  /// aquí, igual que en Supabase Auth; la app nunca la guarda.
  final Map<String, (String, String)> _usuarios = {};
  final Map<String, List<Map<String, dynamic>>> filas = {
    for (final t in Tabla.todas) t: <Map<String, dynamic>>[],
  };

  String? _sesion;
  String? _correo;
  int _siguiente = 1;

  /// Si es true, toda operación falla como si no hubiera internet.
  bool sinRed = false;

  /// Si se pone, la siguiente operación sobre esa tabla o función falla.
  String? fallarEn;

  /// Si es true, registrar() no inicia sesión (pide confirmar el correo).
  bool pedirConfirmacion = false;

  /// Correos a los que se pidió recuperar el acceso.
  final List<String> recuperaciones = [];

  /// Cuántas operaciones se hicieron (lecturas incluidas).
  int operaciones = 0;

  String _nuevoId() => 'id-${_siguiente++}';

  void _revisar(String objetivo) {
    operaciones++;
    if (sinRed) throw ErrorDatos.conexion;
    if (fallarEn == objetivo) {
      fallarEn = null;
      throw ErrorDatos.conexion;
    }
  }

  String get _uid {
    final id = _sesion;
    if (id == null) throw const ErrorDatos('Necesitas iniciar sesión.');
    return id;
  }

  // ---------------- Auth ----------------

  @override
  String? get usuarioId => _sesion;

  @override
  String? get correo => _correo;

  @override
  Future<bool> registrar({
    required String correo,
    required String contrasena,
    required Map<String, dynamic> datos,
  }) async {
    _revisar('auth');
    final clave = correo.toLowerCase();
    if (_usuarios.containsKey(clave)) {
      throw const ErrorDatos('Ya existe una cuenta con ese correo.');
    }
    if (contrasena.length < 6) {
      throw const ErrorDatos(
          'La contraseña es muy débil. Usa al menos 6 caracteres.');
    }
    final id = _nuevoId();
    _usuarios[clave] = (id, contrasena);
    // Igual que el trigger crear_perfil_nuevo_usuario.
    filas[Tabla.perfiles]!.add({
      'id': id,
      'nombre': datos['nombre'] ?? 'Estudiante',
      'municipio': datos['municipio'] ?? 'Otro',
      'moneda': 'MXN',
      'umbral_hormiga_cent': 0,
      'fecha_registro': DateTime.now().toUtc().toIso8601String(),
    });
    if (pedirConfirmacion) return false;
    _sesion = id;
    _correo = correo;
    return true;
  }

  @override
  Future<void> iniciarSesion(String correo, String contrasena) async {
    _revisar('auth');
    final u = _usuarios[correo.toLowerCase()];
    if (u == null || u.$2 != contrasena) {
      throw const ErrorDatos('Correo o contraseña incorrectos.');
    }
    _sesion = u.$1;
    _correo = correo;
  }

  @override
  Future<void> cerrarSesion() async {
    _sesion = null;
    _correo = null;
  }

  @override
  Future<void> recuperarAcceso(String correo) async {
    _revisar('auth');
    recuperaciones.add(correo);
  }

  /// Contraseñas guardadas (para comprobar que la app no las tiene).
  Iterable<String> get contrasenasDeAuth => _usuarios.values.map((u) => u.$2);

  // ---------------- RLS ----------------

  Map<String, dynamic>? _buscar(String tabla, Object? id) {
    for (final f in filas[tabla]!) {
      if (f['id'] == id) return f;
    }
    return null;
  }

  /// Dueño de una fila, resolviendo las tablas hijas por su padre.
  String? _duenio(String tabla, Map<String, dynamic> f) {
    switch (tabla) {
      case Tabla.perfiles:
        return f['id'] as String?;
      case Tabla.gastos:
      case Tabla.actividades:
        final p = _buscar(Tabla.presupuestos, f['presupuesto_id']);
        return p?['usuario_id'] as String?;
      case Tabla.movimientos:
        final m = _buscar(Tabla.metas, f['meta_id']);
        return m?['usuario_id'] as String?;
      default:
        return f['usuario_id'] as String?;
    }
  }

  bool _visible(String tabla, Map<String, dynamic> f) =>
      _duenio(tabla, f) == _uid;

  void _semanaAbierta(Object? presupuestoId) {
    final p = _buscar(Tabla.presupuestos, presupuestoId);
    if (p != null && p['estado'] == 'CERRADO') {
      throw const ErrorDatos('Esa semana está cerrada y es de solo consulta.');
    }
  }

  void _validar(String tabla, Map<String, dynamic> f, {String? excepto}) {
    if (_duenio(tabla, f) != _uid) {
      throw const ErrorDatos('No tienes permiso para hacer esto.');
    }
    if (tabla == Tabla.gastos || tabla == Tabla.actividades) {
      _semanaAbierta(f['presupuesto_id']);
      final c = _buscar(Tabla.categorias, f['categoria_id']);
      if (c == null || c['usuario_id'] != _uid) {
        throw const ErrorDatos('No tienes permiso para hacer esto.');
      }
    }
    if (tabla == Tabla.categorias) {
      final nombre = (f['nombre'] as String).toLowerCase();
      final repetida = filas[tabla]!.any((o) =>
          o['id'] != excepto &&
          o['usuario_id'] == f['usuario_id'] &&
          (o['nombre'] as String).toLowerCase() == nombre);
      if (repetida) {
        throw const ErrorDatos('Ya existe un registro con ese nombre.');
      }
    }
    if (tabla == Tabla.presupuestos) {
      final abiertas = filas[tabla]!.where((o) =>
          o['id'] != excepto &&
          o['usuario_id'] == f['usuario_id'] &&
          o['estado'] != 'CERRADO');
      if (f['estado'] != 'CERRADO' && abiertas.isNotEmpty) {
        throw const ErrorDatos('Ya tienes una semana abierta.');
      }
    }
  }

  // ---------------- Tablas ----------------

  @override
  Future<List<Map<String, dynamic>>> leer(String tabla) async {
    _revisar(tabla);
    return [
      for (final f in filas[tabla]!)
        if (_visible(tabla, f)) Map<String, dynamic>.from(f),
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> insertar(
      String tabla, List<Map<String, dynamic>> nuevas) async {
    _revisar(tabla);
    final listas = <Map<String, dynamic>>[];
    for (final n in nuevas) {
      final f = {
        ...n,
        'id': n['id'] ?? _nuevoId(),
        if (tabla == Tabla.categorias) 'activa': n['activa'] ?? true,
        if (tabla == Tabla.fijos) 'activo': n['activo'] ?? true,
        if (tabla == Tabla.metas) 'activa': n['activa'] ?? true,
        if (tabla == Tabla.lista) 'hecho': n['hecho'] ?? false,
      };
      _validar(tabla, f);
      listas.add(f);
    }
    // Todo o nada, como una sola sentencia SQL.
    filas[tabla]!.addAll(listas);
    return [for (final f in listas) Map<String, dynamic>.from(f)];
  }

  @override
  Future<void> actualizar(
      String tabla, String id, Map<String, dynamic> cambios) async {
    _revisar(tabla);
    final f = _buscar(tabla, id);
    if (f == null || !_visible(tabla, f)) {
      throw const ErrorDatos(
          'No se encontró el registro o no tienes permiso para cambiarlo.');
    }
    if (tabla == Tabla.gastos || tabla == Tabla.actividades) {
      _semanaAbierta(f['presupuesto_id']);
    }
    if (tabla == Tabla.presupuestos && f['estado'] == 'CERRADO') {
      throw const ErrorDatos('Esa semana está cerrada y es de solo consulta.');
    }
    final nueva = {...f, ...cambios};
    _validar(tabla, nueva, excepto: id);
    f.addAll(cambios);
  }

  @override
  Future<void> borrar(String tabla, String id) async {
    _revisar(tabla);
    final f = _buscar(tabla, id);
    if (f == null || !_visible(tabla, f)) {
      throw const ErrorDatos(
          'No se encontró el registro o no tienes permiso para cambiarlo.');
    }
    if (tabla == Tabla.gastos || tabla == Tabla.actividades) {
      _semanaAbierta(f['presupuesto_id']);
    }
    if (tabla == Tabla.categorias) {
      final usada = [...filas[Tabla.gastos]!, ...filas[Tabla.actividades]!]
          .any((g) => g['categoria_id'] == id);
      if (usada) {
        throw const ErrorDatos(
            'No se puede borrar porque tiene gastos o actividades asociados.');
      }
    }
    filas[tabla]!.remove(f);
    if (tabla == Tabla.metas) {
      filas[Tabla.movimientos]!.removeWhere((m) => m['meta_id'] == id);
    }
  }

  @override
  Future<void> upsert(
      String tabla, List<Map<String, dynamic>> nuevas, String conflicto) async {
    _revisar(tabla);
    final columnas = conflicto.split(',');
    for (final n in nuevas) {
      final existente = filas[tabla]!.where(
          (f) => columnas.every((c) => f[c] == n[c]) && _visible(tabla, f));
      if (existente.isEmpty) {
        final f = {...n, 'id': n['id'] ?? _nuevoId()};
        _validar(tabla, f);
        filas[tabla]!.add(f);
      } else {
        existente.first.addAll(n);
      }
    }
  }

  // ---------------- Funciones SQL ----------------

  @override
  Future<dynamic> rpc(String funcion, Map<String, dynamic> p) async {
    _revisar(funcion);
    switch (funcion) {
      case 'cerrar_semana':
        final s = _buscar(Tabla.presupuestos, p['p_presupuesto_id']);
        if (s == null || s['usuario_id'] != _uid || s['estado'] == 'CERRADO') {
          throw const ErrorDatos(
              'No se encontró una semana abierta para cerrar');
        }
        final fin = fechaDeSql(s['fecha_fin']);
        s['estado'] = 'CERRADO';
        s['resumen'] = p['p_resumen'];
        final nuevo = _nuevoId();
        final ingreso = p['p_nuevo_ingreso_cent'] as int;
        filas[Tabla.presupuestos]!.add({
          'id': nuevo,
          'usuario_id': _uid,
          'fecha_inicio': fechaSql(fin.add(const Duration(days: 1))),
          'fecha_fin': fechaSql(fin.add(const Duration(days: 7))),
          'ingreso_cent': ingreso,
          'estado': ingreso > 0 ? 'ACTIVO' : 'BORRADOR',
          'resumen': null,
        });
        return nuevo;

      case 'mover_semana':
        final s = _buscar(Tabla.presupuestos, p['p_presupuesto_id']);
        if (s == null || s['usuario_id'] != _uid || s['estado'] == 'CERRADO') {
          throw const ErrorDatos('No se encontró una semana abierta');
        }
        final inicio = fechaDeSql(p['p_inicio']);
        for (final a in filas[Tabla.actividades]!) {
          if (a['presupuesto_id'] == s['id']) {
            a['dia'] =
                fechaSql(fechaDelDia(inicio, fechaDeSql(a['dia']).weekday));
          }
        }
        s['fecha_inicio'] = fechaSql(inicio);
        s['fecha_fin'] = fechaSql(inicio.add(const Duration(days: 6)));
        return null;

      case 'reasignar_categoria':
        final origen = p['p_origen'];
        final destino = p['p_destino'];
        final c = _buscar(Tabla.categorias, origen);
        if (c == null || c['usuario_id'] != _uid) {
          throw const ErrorDatos('No se encontró la categoría');
        }
        var movidas = 0;
        if (destino != null) {
          for (final t in [Tabla.gastos, Tabla.actividades]) {
            for (final f in filas[t]!) {
              if (f['categoria_id'] == origen &&
                  f['presupuesto_id'] == p['p_presupuesto_id']) {
                f['categoria_id'] = destino;
                movidas++;
              }
            }
          }
        }
        c['activa'] = false;
        return movidas;

      case 'eliminar_mi_cuenta':
        final uid = _uid;
        final presupuestos = filas[Tabla.presupuestos]!
            .where((f) => f['usuario_id'] == uid)
            .map((f) => f['id'])
            .toSet();
        final metas = filas[Tabla.metas]!
            .where((f) => f['usuario_id'] == uid)
            .map((f) => f['id'])
            .toSet();
        filas[Tabla.gastos]!
            .removeWhere((f) => presupuestos.contains(f['presupuesto_id']));
        filas[Tabla.actividades]!
            .removeWhere((f) => presupuestos.contains(f['presupuesto_id']));
        filas[Tabla.movimientos]!
            .removeWhere((f) => metas.contains(f['meta_id']));
        filas[Tabla.perfiles]!.removeWhere((f) => f['id'] == uid);
        for (final t in Tabla.todas) {
          filas[t]!.removeWhere((f) => f['usuario_id'] == uid);
        }
        _usuarios.removeWhere((_, u) => u.$1 == uid);
        return null;
    }
    throw ErrorDatos('Función desconocida: $funcion');
  }
}
