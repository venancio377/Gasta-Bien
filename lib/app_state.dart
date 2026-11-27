import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'data/base_datos.dart';
import 'data/cache_local.dart';
import 'data/repositorio.dart';
import 'data/supabase_base_datos.dart';
import 'models.dart';

/// Convierte pesos a centavos enteros (solo se usa al leer un número).
int aCentavos(double valor) => (valor * 100).round();

DateTime soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

int diasEntre(DateTime a, DateTime b) {
  final ua = DateTime.utc(a.year, a.month, a.day);
  final ub = DateTime.utc(b.year, b.month, b.day);
  return ub.difference(ua).inDays;
}

DateTime lunesDe(DateTime d) {
  final f = soloFecha(d);
  return f.subtract(Duration(days: f.weekday - 1));
}

/// Un gasto efectivamente hecho: sale de un gasto suelto o de una actividad
/// marcada como realizada.
class GastoReal {
  GastoReal({
    required this.nombre,
    required this.categoriaId,
    required this.montoCent,
    required this.fecha,
    required this.esHormiga,
    required this.deActividad,
    this.semanaCerrada = false,
  });

  final String nombre;
  final String categoriaId;
  final int montoCent;
  final DateTime fecha;
  final bool esHormiga;
  final bool deActividad;

  /// True si viene de una semana cerrada (solo consulta).
  final bool semanaCerrada;
}

/// Resultado de entrar a la app (registro, inicio de sesión o splash).
enum Acceso {
  /// Hay sesión y la semana ya tiene presupuesto: ir a Inicio.
  inicio,

  /// Hay sesión pero falta definir el presupuesto: ir a Configuración.
  configuracion,

  /// La cuenta se creó, pero Supabase pide confirmar el correo.
  confirmarCorreo,

  /// No hay sesión.
  sinSesion,

  /// Algo falló (el mensaje ya se mostró).
  error,
}

/// Estado global de la app.
///
/// Los datos viven en Supabase. Cada cambio se guarda primero en el
/// servidor y solo si sale bien se aplica aquí; si falla, la pantalla queda
/// como estaba y se muestra un mensaje en español.
class AppState extends ChangeNotifier {
  AppState({Repositorio? repositorio, CacheLocal? cache})
      : _repoInyectado = repositorio,
        _cache = cache ?? CachePreferencias() {
    inicioSemana = lunesDe(DateTime.now());
  }

  Repositorio? _repoInyectado;
  Repositorio get _repo => _repoInyectado ??= Repositorio(SupabaseBaseDatos());
  final CacheLocal _cache;

  /// Muestra avisos (lo conecta main.dart con un SnackBar global).
  void Function(String mensaje)? alAvisar;

  /// Último mensaje de error (útil en pruebas y para pantallas).
  String? ultimoError;

  Usuario? usuario; // sesión activa

  /// True si los datos vienen de la copia local porque no hubo conexión.
  /// En ese modo la app solo consulta: no guarda cambios.
  bool sinConexion = false;

  // ---------------- Datos ----------------
  String? _presupuestoId;
  int _ingresoCent = 0;
  late DateTime inicioSemana;
  int umbralHormigaCent = 0; // 0 = sin umbral

  final List<Categoria> categorias = [];
  final List<Gasto> gastos = [];
  final List<Actividad> actividades = [];
  final List<GastoFijo> fijos = [];
  MetaAhorro? meta;
  final List<MovimientoAhorro> movimientos = [];
  final List<ElementoLista> lista = [];
  final List<SemanaCerrada> historial = [];

  final Map<TipoRecordatorio, bool> recordatorios = {
    for (final t in TipoRecordatorio.values) t: false,
  };
  TimeOfDay horaRecordatorio = const TimeOfDay(hour: 20, minute: 0);

  // ---------------- Guardado ----------------

  void _avisar(String mensaje) {
    ultimoError = mensaje;
    alAvisar?.call(mensaje);
  }

  /// Ejecuta un guardado: [accion] habla con Supabase y luego cambia el
  /// estado local. Si Supabase falla, el estado local no se toca.
  Future<bool> _guardar(Future<void> Function() accion) async {
    if (sinConexion) {
      _avisar('Sin conexión: estás viendo tu última copia guardada. '
          'Conéctate y vuelve a abrir la app para hacer cambios.');
      return false;
    }
    try {
      await accion();
      ultimoError = null;
      notifyListeners();
      unawaited(_refrescarCache());
      return true;
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return false;
    }
  }

  String get _semanaId {
    final id = _presupuestoId;
    if (id == null) {
      throw const ErrorDatos(
          'No se encontró tu semana. Cierra y vuelve a abrir la app.');
    }
    return id;
  }

  // ---------------- Sesión ----------------

  bool get haySesion => _repo.bd.usuarioId != null;

  /// Crea la cuenta en Supabase Auth. La contraseña no se guarda en la app.
  Future<Acceso> registrar({
    required String nombre,
    required String correo,
    required String contrasena,
    required String municipio,
  }) async {
    try {
      final conSesion = await _repo.registrar(
        nombre: nombre,
        correo: correo.trim(),
        contrasena: contrasena,
        municipio: municipio,
      );
      if (!conSesion) return Acceso.confirmarCorreo;
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return Acceso.error;
    }
    return cargar();
  }

  Future<Acceso> iniciarSesion(String correo, String contrasena) async {
    try {
      await _repo.iniciarSesion(correo.trim(), contrasena);
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return Acceso.error;
    }
    return cargar();
  }

  /// Envía el correo para recuperar el acceso. Devuelve true si se envió.
  Future<bool> recuperarAcceso(String correo) async {
    try {
      await _repo.recuperarAcceso(correo.trim());
      return true;
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return false;
    }
  }

  Future<void> cerrarSesion() async {
    try {
      await _repo.cerrarSesion();
    } on ErrorDatos {
      // Aunque falle la red, la sesión local se descarta.
    }
    await _cache.borrar();
    limpiar();
  }

  /// Borra la cuenta y todos sus datos en Supabase (función SQL con
  /// privilegios, sin service_role en la app). Devuelve false si no se pudo.
  Future<bool> eliminarCuenta() async {
    if (sinConexion) {
      _avisar('Necesitas conexión para eliminar tu cuenta.');
      return false;
    }
    try {
      await _repo.eliminarCuenta();
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return false;
    }
    await _cache.borrar();
    limpiar();
    return true;
  }

  /// Deja el estado en blanco (sin sesión).
  void limpiar() {
    usuario = null;
    sinConexion = false;
    ultimoError = null;
    _presupuestoId = null;
    _ingresoCent = 0;
    umbralHormigaCent = 0;
    categorias.clear();
    gastos.clear();
    actividades.clear();
    fijos.clear();
    meta = null;
    movimientos.clear();
    lista.clear();
    historial.clear();
    for (final t in TipoRecordatorio.values) {
      recordatorios[t] = false;
    }
    horaRecordatorio = const TimeOfDay(hour: 20, minute: 0);
    inicioSemana = lunesDe(DateTime.now());
    notifyListeners();
  }

  // ---------------- Carga ----------------

  /// Carga todo desde Supabase. Si no hay red, usa la última copia local
  /// (solo consulta).
  Future<Acceso> cargar() async {
    final uid = _repo.bd.usuarioId;
    if (uid == null) return Acceso.sinSesion;
    final correo = _repo.bd.correo ?? '';
    try {
      var filas = await _repo.leerFilas();
      if (await _repo.prepararCuenta(filas, lunesDe(DateTime.now()))) {
        filas = await _repo.leerFilas();
      }
      _aplicar(Repositorio.interpretar(filas, usuarioId: uid, correo: correo));
      sinConexion = false;
      ultimoError = null;
      notifyListeners();
      unawaited(_cache.guardar(uid, {'correo': correo, 'filas': filas}));
    } on ErrorDatos catch (e) {
      if (e.sinConexion && await _cargarDeCache(uid)) {
        _avisar('Sin conexión: mostrando tu última copia guardada. '
            'Puedes consultar, pero no guardar cambios.');
        return Acceso.inicio;
      }
      _avisar(e.mensaje);
      return Acceso.error;
    }
    return _ingresoCent > 0 ? Acceso.inicio : Acceso.configuracion;
  }

  Future<bool> _cargarDeCache(String uid) async {
    final copia = await _cache.leer(uid);
    if (copia == null) return false;
    try {
      final filas = {
        for (final t in Tabla.todas)
          t: [
            for (final f in (copia['filas'] as Map)[t] as List? ?? const [])
              Map<String, dynamic>.from(f as Map),
          ],
      };
      _aplicar(Repositorio.interpretar(filas,
          usuarioId: uid, correo: (copia['correo'] ?? '') as String));
      sinConexion = true;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Vuelve a leer las tablas para dejar la copia local al día.
  bool _refrescando = false;
  bool _refrescarOtraVez = false;

  Future<void> _refrescarCache() async {
    final uid = _repo.bd.usuarioId;
    if (uid == null) return;
    if (_refrescando) {
      _refrescarOtraVez = true;
      return;
    }
    _refrescando = true;
    try {
      do {
        _refrescarOtraVez = false;
        final filas = await _repo.leerFilas();
        await _cache.guardar(uid, {'correo': _repo.bd.correo, 'filas': filas});
      } while (_refrescarOtraVez);
    } catch (_) {
      // La caché es opcional.
    } finally {
      _refrescando = false;
    }
  }

  void _aplicar(DatosUsuario d) {
    usuario = d.usuario;
    umbralHormigaCent = d.umbralHormigaCent;
    categorias
      ..clear()
      ..addAll(d.categorias);
    fijos
      ..clear()
      ..addAll(d.fijos);
    _presupuestoId = d.semana?.id;
    _ingresoCent = d.semana?.ingresoCent ?? 0;
    inicioSemana = d.semana?.inicio ?? lunesDe(DateTime.now());
    gastos
      ..clear()
      ..addAll(d.gastos);
    actividades
      ..clear()
      ..addAll(d.actividades);
    meta = d.meta;
    movimientos
      ..clear()
      ..addAll(d.movimientos);
    lista
      ..clear()
      ..addAll(d.lista);
    historial
      ..clear()
      ..addAll(d.historial);
    recordatorios.addAll(d.recordatorios);
    horaRecordatorio = d.hora;
  }

  // ---------------- Semana y presupuesto ----------------

  DateTime get finSemana => inicioSemana.add(const Duration(days: 6));

  EstadoPresupuesto get estadoSemana =>
      _ingresoCent > 0 ? EstadoPresupuesto.activo : EstadoPresupuesto.borrador;

  /// Cambia el primer día de la semana. Las actividades conservan su día.
  Future<bool> definirInicioSemana(DateTime fecha) {
    final nuevo = soloFecha(fecha);
    return _guardar(() async {
      await _repo.moverSemana(_semanaId, nuevo);
      inicioSemana = nuevo;
    });
  }

  /// Configuración inicial: presupuesto de la semana y meta opcional.
  /// La meta puede llevar monto, porcentaje o ambos. Devuelve un mensaje
  /// de error o null si quedó guardado.
  Future<String?> configurarSemana({
    required int ingresoCent,
    String? metaNombre,
    int? montoMetaCent,
    double? porcentaje,
  }) async {
    if (ingresoCent <= 0) return 'El presupuesto debe ser mayor a 0';
    if (metaNombre != null) {
      if (montoMetaCent == null && porcentaje == null) {
        return 'Elige un monto, un porcentaje o ambos para tu meta';
      }
      if (porcentaje != null && (porcentaje <= 0 || porcentaje > 100)) {
        return 'El porcentaje debe ser mayor a 0 y hasta 100';
      }
    }
    if (!await definirPresupuestoCent(ingresoCent)) return ultimoError;
    if (metaNombre != null &&
        !await guardarMeta(metaNombre,
            montoMetaCent: montoMetaCent, porcentaje: porcentaje)) {
      return ultimoError;
    }
    return null;
  }

  /// Presupuesto de la semana en pesos (se convierte a centavos).
  Future<bool> definirPresupuesto(double monto) =>
      definirPresupuestoCent(aCentavos(monto));

  Future<bool> definirPresupuestoCent(int cent) {
    return _guardar(() async {
      await _repo.guardarIngreso(_semanaId, cent);
      _ingresoCent = cent;
    });
  }

  /// Días que quedan de la semana contando hoy.
  int get diasRestantes {
    final d = diasEntre(DateTime.now(), finSemana) + 1;
    return d.clamp(0, 7);
  }

  int get ingresoCent => _ingresoCent;

  /// Gastos fijos activos que corresponden a la semana en curso.
  List<GastoFijo> get fijosAplicables => fijos
      .where((f) => f.activo && f.aplicaEn(inicioSemana, finSemana))
      .toList();

  int get fijosCent => fijosAplicables.fold(0, (s, f) => s + f.montoCent);

  /// Dinero libre = ingreso semanal menos los gastos fijos de la semana.
  int get dineroLibreCent => _ingresoCent - fijosCent;

  /// Ahorro que se reserva si la meta se definió como porcentaje.
  int get reservaAhorroCent {
    final m = meta;
    final p = m?.porcentajeAhorro;
    if (m == null || !m.activa || p == null) return 0;
    final libre = dineroLibreCent;
    if (libre <= 0) return 0;
    return (libre * p / 100).round();
  }

  /// Lo que se puede gastar: dinero libre menos el ahorro reservado.
  int get presupuestoGastableCent => dineroLibreCent - reservaAhorroCent;

  int get gastadoCent => gastosReales.fold(0, (s, g) => s + g.montoCent);

  /// Saldo disponible = presupuesto gastable menos el gasto real.
  int get disponibleCent => presupuestoGastableCent - gastadoCent;

  /// Avance de la barra: gasto real respecto del presupuesto gastable.
  double get avancePresupuesto {
    final base = presupuestoGastableCent;
    if (base <= 0) return gastadoCent > 0 ? 1 : 0;
    return (gastadoCent / base).clamp(0.0, 1.0);
  }

  int get disponiblePorDiaCent =>
      diasRestantes <= 0 ? 0 : (disponibleCent / diasRestantes).round();

  // ---------------- Categorías ----------------

  List<Categoria> get categoriasActivas =>
      categorias.where((c) => c.activa).toList();

  Categoria categoriaPorId(String id) => categorias.firstWhere(
        (c) => c.id == id,
        orElse: () => categorias.isNotEmpty
            ? categorias.first
            : Categoria(
                id: id,
                nombre: 'Categoría',
                icono: Icons.category_outlined,
                color: coloresCategoria.last),
      );

  Future<bool> agregarCategoria(String nombre, IconData icono, Color color,
      {bool hormiga = false}) {
    return _guardar(() async {
      final id = await _repo.crearCategoria(nombre, icono, color, hormiga);
      categorias.add(Categoria(
        id: id,
        nombre: nombre,
        icono: icono,
        color: color,
        esHormigaPorDefecto: hormiga,
      ));
    });
  }

  Future<bool> editarCategoria(
      String id, String nombre, IconData icono, Color color, bool hormiga) {
    return _guardar(() async {
      await _repo.editarCategoria(id, nombre, icono, color, hormiga);
      final c = categoriaPorId(id);
      c.nombre = nombre;
      c.icono = icono;
      c.color = color;
      c.esHormigaPorDefecto = hormiga;
    });
  }

  /// Activa o desactiva sin reasignar nada.
  Future<bool> alternarCategoria(String id) {
    final c = categoriaPorId(id);
    return _guardar(() async {
      await _repo.activarCategoria(id, !c.activa);
      c.activa = !c.activa;
    });
  }

  /// Cuántos gastos y actividades de la semana en curso usan la categoría.
  int usosEnSemanaActual(String id) =>
      gastos.where((g) => g.categoriaId == id).length +
      actividades.where((a) => a.categoriaId == id).length;

  /// Desactiva una categoría. Si se indica [reasignarA], antes pasa a esa
  /// categoría los gastos y actividades de la semana en curso, todo en una
  /// sola operación. Las semanas cerradas no se tocan: son de solo consulta.
  Future<bool> desactivarCategoria(String id, {String? reasignarA}) {
    final destino = reasignarA == id ? null : reasignarA;
    return _guardar(() async {
      await _repo.desactivarCategoria(id, destino, _presupuestoId);
      if (destino != null) {
        for (var i = 0; i < gastos.length; i++) {
          if (gastos[i].categoriaId == id) {
            gastos[i] = gastos[i].copyWith(categoriaId: destino);
          }
        }
        for (final a in actividades) {
          if (a.categoriaId == id) a.categoriaId = destino;
        }
      }
      categoriaPorId(id).activa = false;
    });
  }

  /// Una categoría con gastos (actuales o históricos) no se puede eliminar.
  bool categoriaTieneGastos(String id) {
    if (gastos.any((g) => g.categoriaId == id)) return true;
    if (actividades.any((a) => a.categoriaId == id)) return true;
    return historial.any((s) =>
        s.gastos.any((g) => g.categoriaId == id) ||
        s.actividades.any((a) => a.categoriaId == id));
  }

  /// Elimina solo si no tiene gastos. Devuelve false si no se pudo.
  Future<bool> eliminarCategoria(String id) async {
    if (categoriaTieneGastos(id)) return false;
    return _guardar(() async {
      await _repo.eliminarCategoria(id);
      categorias.removeWhere((c) => c.id == id);
    });
  }

  /// Todos los gastos de una categoría: los de la semana en curso y los de
  /// las semanas cerradas, del más reciente al más viejo.
  List<GastoReal> gastosDeCategoria(String id) {
    final lista = [
      ...gastosReales.where((g) => g.categoriaId == id),
      for (final s in historial) ...[
        for (final g in s.gastos.where((g) => g.categoriaId == id))
          GastoReal(
            nombre: g.concepto,
            categoriaId: g.categoriaId,
            montoCent: g.montoCent,
            fecha: g.fecha,
            esHormiga: g.esHormiga,
            deActividad: false,
            semanaCerrada: true,
          ),
        for (final a
            in s.actividades.where((a) => a.realizada && a.categoriaId == id))
          GastoReal(
            nombre: a.nombre,
            categoriaId: a.categoriaId,
            montoCent: a.realCent ?? a.planeadoCent,
            fecha: a.fechaRealizada ?? s.fin,
            esHormiga: a.esHormiga,
            deActividad: true,
            semanaCerrada: true,
          ),
      ],
    ];
    lista.sort((a, b) => b.fecha.compareTo(a.fecha));
    return lista;
  }

  // ---------------- Gastos ----------------

  /// Un gasto es hormiga si se marcó a mano, si su categoría lo es por
  /// defecto o si su monto no pasa del umbral configurado.
  bool _clasificaHormiga(String categoriaId, int montoCent, bool marcado) {
    if (marcado) return true;
    if (categoriaPorId(categoriaId).esHormigaPorDefecto) return true;
    return umbralHormigaCent > 0 && montoCent <= umbralHormigaCent;
  }

  Future<bool> definirUmbralHormiga(int cent) {
    final valor = cent < 0 ? 0 : cent;
    return _guardar(() async {
      await _repo.guardarUmbralHormiga(valor);
      umbralHormigaCent = valor;
    });
  }

  Future<bool> agregarGasto(String concepto, int montoCent, String categoriaId,
      {bool hormiga = false}) {
    return _guardar(() async {
      final fecha = DateTime.now();
      final esHormiga = _clasificaHormiga(categoriaId, montoCent, hormiga);
      final id = await _repo.crearGasto(
          _semanaId, concepto, montoCent, categoriaId, fecha, esHormiga);
      gastos.insert(
        0,
        Gasto(
          id: id,
          concepto: concepto,
          montoCent: montoCent,
          categoriaId: categoriaId,
          fecha: fecha,
          esHormiga: esHormiga,
        ),
      );
    });
  }

  Future<bool> eliminarGasto(String id) {
    return _guardar(() async {
      await _repo.eliminarGasto(id);
      gastos.removeWhere((g) => g.id == id);
    });
  }

  /// Gastos sueltos más actividades realizadas, del más reciente al más viejo.
  List<GastoReal> get gastosReales {
    final lista = <GastoReal>[
      for (final g in gastos)
        GastoReal(
          nombre: g.concepto,
          categoriaId: g.categoriaId,
          montoCent: g.montoCent,
          fecha: g.fecha,
          esHormiga: g.esHormiga,
          deActividad: false,
        ),
      for (final a in actividades.where((a) => a.realizada))
        GastoReal(
          nombre: a.nombre,
          categoriaId: a.categoriaId,
          montoCent: a.realCent ?? a.planeadoCent,
          fecha: a.fechaRealizada ?? DateTime.now(),
          esHormiga: a.esHormiga,
          deActividad: true,
        ),
    ];
    lista.sort((a, b) => b.fecha.compareTo(a.fecha));
    return lista;
  }

  Map<String, int> get gastoPorCategoriaCent {
    final mapa = <String, int>{};
    for (final g in gastosReales) {
      mapa[g.categoriaId] = (mapa[g.categoriaId] ?? 0) + g.montoCent;
    }
    return mapa;
  }

  List<GastoReal> get gastosHormiga =>
      gastosReales.where((g) => g.esHormiga).toList();

  int get hormigaCent => gastosHormiga.fold(0, (s, g) => s + g.montoCent);

  // ---------------- Actividades ----------------

  int get planeadoCent => actividades
      .where((a) => a.estado != EstadoActividad.omitida)
      .fold(0, (s, a) => s + a.planeadoCent);

  int get pendienteCent => actividades
      .where((a) => a.estado == EstadoActividad.pendiente)
      .fold(0, (s, a) => s + a.planeadoCent);

  int _contar(EstadoActividad e) =>
      actividades.where((a) => a.estado == e).length;

  int get actividadesPendientes => _contar(EstadoActividad.pendiente);
  int get actividadesRealizadas => _contar(EstadoActividad.realizada);
  int get actividadesOmitidas => _contar(EstadoActividad.omitida);

  void _ordenarActividades() =>
      actividades.sort((a, b) => fechaDelDia(inicioSemana, a.dia)
          .compareTo(fechaDelDia(inicioSemana, b.dia)));

  Future<bool> agregarActividad(
      String nombre, int dia, int planeadoCent, String categoriaId,
      {bool hormiga = false}) {
    return _guardar(() async {
      final nueva = Actividad(
        id: '',
        nombre: nombre,
        dia: dia,
        planeadoCent: planeadoCent,
        categoriaId: categoriaId,
        esHormiga: hormiga,
      );
      final id = await _repo.crearActividad(_semanaId, nueva, inicioSemana);
      actividades.add(Actividad(
        id: id,
        nombre: nombre,
        dia: dia,
        planeadoCent: planeadoCent,
        categoriaId: categoriaId,
        esHormiga: hormiga,
      ));
      _ordenarActividades();
    });
  }

  Actividad _actividad(String id) => actividades.firstWhere((x) => x.id == id);

  /// True si la actividad ya está realizada y el cambio mueve su gasto real:
  /// otro monto real, otra categoría o la marca de hormiga.
  bool cambioAfectaGastoReal(String id,
      {required String categoriaId, required bool hormiga, int? realCent}) {
    final a = _actividad(id);
    if (!a.realizada) return false;
    return categoriaId != a.categoriaId ||
        hormiga != a.esHormiga ||
        (realCent != null && realCent != a.realCent);
  }

  /// Guarda una copia modificada y, si sale bien, la aplica.
  /// Prueba el cambio en una copia, lo guarda en Supabase y, si sale bien,
  /// lo aplica a la actividad original. Si falla, la original no cambia.
  Future<bool> _guardarActividad(
      String id, void Function(Actividad a) cambiar) {
    return _guardar(() async {
      final original = _actividad(id);
      final copia = original.copia();
      cambiar(copia);
      await _repo.guardarActividad(copia, inicioSemana);
      original
        ..nombre = copia.nombre
        ..dia = copia.dia
        ..planeadoCent = copia.planeadoCent
        ..categoriaId = copia.categoriaId
        ..estado = copia.estado
        ..realCent = copia.realCent
        ..fechaRealizada = copia.fechaRealizada
        ..esHormiga = copia.esHormiga;
      _ordenarActividades();
    });
  }

  Future<bool> editarActividad(String id, String nombre, int dia,
      int planeadoCent, String categoriaId, bool hormiga,
      {int? realCent}) {
    return _guardarActividad(id, (a) {
      a.nombre = nombre;
      a.dia = dia;
      a.planeadoCent = planeadoCent;
      a.categoriaId = categoriaId;
      a.esHormiga = hormiga;
      if (a.realizada && realCent != null) a.realCent = realCent;
    });
  }

  /// Cambia el estado. Al marcar como realizada se guarda el monto real
  /// aparte del planeado (si no se indica, se usa el planeado).
  Future<bool> marcarActividad(String id, EstadoActividad nuevo,
      {int? realCent}) {
    return _guardarActividad(id, (a) {
      a.estado = nuevo;
      if (nuevo == EstadoActividad.realizada) {
        a.realCent = realCent ?? a.realCent ?? a.planeadoCent;
        a.fechaRealizada = DateTime.now();
        a.esHormiga =
            _clasificaHormiga(a.categoriaId, a.realCent!, a.esHormiga);
      } else {
        a.realCent = null;
        a.fechaRealizada = null;
      }
    });
  }

  Future<bool> eliminarActividad(String id) {
    return _guardar(() async {
      await _repo.eliminarActividad(id);
      actividades.removeWhere((a) => a.id == id);
    });
  }

  // ---------------- Gastos fijos ----------------

  Future<bool> agregarFijo(
      String nombre, int montoCent, Periodicidad p, int dia) {
    return _guardar(() async {
      final id = await _repo.crearFijo(nombre, montoCent, p, dia);
      fijos.add(GastoFijo(
        id: id,
        nombre: nombre,
        montoCent: montoCent,
        periodicidad: p,
        diaCobro: dia,
      ));
    });
  }

  Future<bool> editarFijo(
      String id, String nombre, int montoCent, Periodicidad p, int dia) {
    return _guardar(() async {
      await _repo.editarFijo(id, nombre, montoCent, p, dia);
      final f = fijos.firstWhere((x) => x.id == id);
      f.nombre = nombre;
      f.montoCent = montoCent;
      f.periodicidad = p;
      f.diaCobro = dia;
    });
  }

  Future<bool> alternarFijo(String id) {
    final f = fijos.firstWhere((x) => x.id == id);
    return _guardar(() async {
      await _repo.activarFijo(id, !f.activo);
      f.activo = !f.activo;
    });
  }

  Future<bool> eliminarFijo(String id) {
    return _guardar(() async {
      await _repo.eliminarFijo(id);
      fijos.removeWhere((f) => f.id == id);
    });
  }

  // ---------------- Meta y movimientos de ahorro ----------------

  int get ahorradoCent => movimientos.fold(
        0,
        (s, m) => m.tipo == TipoMovimiento.aportacion
            ? s + m.montoCent
            : s - m.montoCent,
      );

  double get avanceMeta {
    final m = meta;
    final objetivo = m?.montoMetaCent;
    if (m == null || objetivo == null || objetivo <= 0) return 0;
    return (ahorradoCent / objetivo).clamp(0.0, 1.0);
  }

  Future<bool> guardarMeta(String nombre,
      {int? montoMetaCent, double? porcentaje}) {
    return _guardar(() async {
      final actual = meta;
      if (actual == null) {
        final inicio = soloFecha(DateTime.now());
        final id =
            await _repo.crearMeta(nombre, montoMetaCent, porcentaje, inicio);
        meta = MetaAhorro(
          id: id,
          nombre: nombre,
          montoMetaCent: montoMetaCent,
          porcentajeAhorro: porcentaje,
          fechaInicio: inicio,
        );
      } else {
        await _repo.editarMeta(actual.id, nombre, montoMetaCent, porcentaje);
        actual.nombre = nombre;
        actual.montoMetaCent = montoMetaCent;
        actual.porcentajeAhorro = porcentaje;
      }
    });
  }

  /// Registra una aportación o un retiro. Devuelve un mensaje de error
  /// si no se puede, o null si quedó registrado.
  Future<String?> registrarMovimiento(
      TipoMovimiento tipo, int montoCent, DateTime fecha, String nota) async {
    final m = meta;
    if (m == null) return 'Primero define una meta de ahorro';
    if (montoCent <= 0) return 'El monto debe ser mayor a 0';
    if (tipo == TipoMovimiento.retiro && montoCent > ahorradoCent) {
      return 'No puedes retirar más de lo que llevas ahorrado';
    }
    final ok = await _guardar(() async {
      final id =
          await _repo.crearMovimiento(m.id, tipo, montoCent, fecha, nota);
      movimientos.insert(
        0,
        MovimientoAhorro(
          id: id,
          metaId: m.id,
          tipo: tipo,
          montoCent: montoCent,
          fecha: fecha,
          nota: nota,
        ),
      );
      movimientos.sort((a, b) => b.fecha.compareTo(a.fecha));
    });
    return ok ? null : ultimoError;
  }

  Future<bool> eliminarMeta() {
    final m = meta;
    if (m == null) return Future.value(true);
    return _guardar(() async {
      await _repo.eliminarMeta(m.id);
      meta = null;
      movimientos.clear();
    });
  }

  // ---------------- Cierre de semana ----------------

  /// Resumen calculado de la semana en curso (no se guarda en el historial).
  SemanaCerrada resumenActual() => _instantanea(_presupuestoId ?? '');

  SemanaCerrada _instantanea(String id) {
    return SemanaCerrada(
      id: id,
      inicio: inicioSemana,
      fin: finSemana,
      ingresoCent: _ingresoCent,
      fijosCent: fijosCent,
      reservaAhorroCent: reservaAhorroCent,
      planeadoCent: planeadoCent,
      gastadoCent: gastadoCent,
      hormigaCent: hormigaCent,
      porCategoriaCent: Map<String, int>.from(gastoPorCategoriaCent),
      pendientes: actividadesPendientes,
      realizadas: actividadesRealizadas,
      omitidas: actividadesOmitidas,
      gastos: List<Gasto>.from(gastos),
      actividades: [for (final a in actividades) a.copia()],
      nombresCategoria: {for (final c in categorias) c.id: c.nombre},
    );
  }

  /// Guarda la semana en el historial y arranca la siguiente sin tocar
  /// lo ya cerrado. En Supabase pasa a CERRADO con su resumen en una sola
  /// operación. Los gastos fijos y la meta se conservan.
  Future<bool> cerrarSemana({int? nuevoIngresoCent}) {
    return _guardar(() async {
      final cerrada = _instantanea(_semanaId);
      final ingreso = nuevoIngresoCent ?? _ingresoCent;
      final nuevoId =
          await _repo.cerrarSemana(cerrada.id, cerrada.resumenJson(), ingreso);
      historial.insert(0, cerrada);
      gastos.clear();
      actividades.clear();
      _presupuestoId = nuevoId;
      inicioSemana = soloFecha(finSemana.add(const Duration(days: 1)));
      _ingresoCent = ingreso;
    });
  }

  // ---------------- Recordatorios ----------------

  Future<bool> alternarRecordatorio(TipoRecordatorio t, bool activo) {
    return _guardar(() async {
      await _repo.guardarRecordatorios(
          {...recordatorios, t: activo}, horaRecordatorio);
      recordatorios[t] = activo;
    });
  }

  Future<bool> definirHoraRecordatorio(TimeOfDay hora) {
    return _guardar(() async {
      await _repo.guardarRecordatorios(recordatorios, hora);
      horaRecordatorio = hora;
    });
  }

  // ---------------- Exportar ----------------

  /// Lee de Supabase todas las tablas del usuario y las devuelve como JSON
  /// legible (sin contraseña: la app nunca la tiene). Null si falló.
  Future<String?> exportarDatos() async {
    try {
      final filas = await _repo.leerFilas();
      return const JsonEncoder.withIndent('  ').convert({
        'app': 'Gasta Bien',
        'exportado': DateTime.now().toIso8601String(),
        'correo': usuario?.correo,
        'nota':
            'Los importes están en centavos (por ejemplo 15050 = \$150.50).',
        'tablas': filas,
      });
    } on ErrorDatos catch (e) {
      _avisar(e.mensaje);
      return null;
    }
  }

  // ---------------- Lista de control ----------------

  int get pendientesLista => lista.where((e) => !e.hecho).length;

  Future<bool> agregarElemento(String texto) {
    return _guardar(() async {
      final id = await _repo.crearElemento(texto);
      lista.add(ElementoLista(id: id, texto: texto));
    });
  }

  Future<bool> alternarElemento(String id) {
    final e = lista.firstWhere((x) => x.id == id);
    return _guardar(() async {
      await _repo.marcarElemento(id, !e.hecho);
      e.hecho = !e.hecho;
    });
  }

  Future<bool> eliminarElemento(String id) {
    return _guardar(() async {
      await _repo.eliminarElemento(id);
      lista.removeWhere((e) => e.id == id);
    });
  }

  Future<bool> reiniciarLista() {
    return _guardar(() async {
      await _repo.reiniciarLista(lista);
      for (final e in lista) {
        e.hecho = false;
      }
    });
  }
}

/// Instancia usada por todas las pantallas. Las pruebas la reemplazan por
/// una que usa una base de datos falsa.
AppState estado = AppState();
