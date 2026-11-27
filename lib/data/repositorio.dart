import 'package:flutter/material.dart';

import '../models.dart';
import 'base_datos.dart';

/// Nombres de las tablas en Supabase.
abstract final class Tabla {
  static const perfiles = 'perfiles';
  static const categorias = 'categorias';
  static const fijos = 'gastos_fijos';
  static const presupuestos = 'presupuestos_semanales';
  static const metas = 'metas_ahorro';
  static const movimientos = 'movimientos_ahorro';
  static const actividades = 'actividades';
  static const gastos = 'gastos';
  static const recordatorios = 'recordatorios';
  static const lista = 'lista_control';

  static const todas = [
    perfiles,
    categorias,
    fijos,
    presupuestos,
    metas,
    movimientos,
    actividades,
    gastos,
    recordatorios,
    lista,
  ];
}

/// Semana abierta (BORRADOR o ACTIVO).
class SemanaAbierta {
  SemanaAbierta({
    required this.id,
    required this.inicio,
    required this.ingresoCent,
    required this.estado,
  });

  final String id;
  final DateTime inicio;
  final int ingresoCent;
  final EstadoPresupuesto estado;
}

/// Todo lo que la app necesita de un usuario, ya convertido a modelos.
class DatosUsuario {
  DatosUsuario({
    required this.usuario,
    required this.umbralHormigaCent,
    required this.categorias,
    required this.fijos,
    required this.semana,
    required this.gastos,
    required this.actividades,
    required this.meta,
    required this.movimientos,
    required this.lista,
    required this.historial,
    required this.recordatorios,
    required this.hora,
  });

  final Usuario usuario;
  final int umbralHormigaCent;
  final List<Categoria> categorias;
  final List<GastoFijo> fijos;
  final SemanaAbierta? semana;
  final List<Gasto> gastos;
  final List<Actividad> actividades;
  final MetaAhorro? meta;
  final List<MovimientoAhorro> movimientos;
  final List<ElementoLista> lista;
  final List<SemanaCerrada> historial;
  final Map<TipoRecordatorio, bool> recordatorios;
  final TimeOfDay hora;
}

// ---------------- Conversión de fechas ----------------

/// 'AAAA-MM-DD' para columnas date.
String fechaSql(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Fecha local (sin hora) desde una columna date.
DateTime fechaDeSql(Object? v) {
  final d = DateTime.parse(v.toString());
  return DateTime(d.year, d.month, d.day);
}

/// Instante en UTC para columnas timestamptz.
String instanteSql(DateTime d) => d.toUtc().toIso8601String();

DateTime instanteDeSql(Object? v) => DateTime.parse(v.toString()).toLocal();

/// Día de la semana (1-7) -> fecha dentro de la semana que empieza en
/// [inicio].
DateTime fechaDelDia(DateTime inicio, int dia) {
  final offset = (dia - inicio.weekday) % 7;
  return DateTime(inicio.year, inicio.month, inicio.day + offset);
}

int _entero(Object? v) => v is int ? v : int.parse(v.toString());

int? _enteroONulo(Object? v) => v == null ? null : _entero(v);

String _hora(TimeOfDay h) =>
    '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}';

TimeOfDay _horaDeSql(Object? v) {
  final partes = (v ?? '20:00').toString().split(':');
  return TimeOfDay(
      hour: int.tryParse(partes[0]) ?? 20,
      minute: partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0);
}

/// Categorías que se crean la primera vez que alguien inicia sesión.
const categoriasBase = [
  ('Comida', 'restaurant', 0, false),
  ('Transporte', 'directions_bus', 1, false),
  ('Renta y servicios', 'home_work', 2, false),
  ('Escuela', 'school', 3, false),
  ('Ocio', 'sports_esports', 4, false),
  ('Antojos y café', 'local_cafe', 0, true),
  ('Otro', 'category', 5, false),
];

const listaBase = [
  'Pagar la renta del cuarto',
  'Comprar la despensa de la semana',
  'Separar el pasaje de ida y vuelta a casa',
  'Revisar el saldo de la tarjeta de transporte',
  'Anotar los gastos del día',
];

/// Capa repositorio: convierte entre filas de las tablas y modelos de la
/// app. No guarda estado; AppState decide cuándo llamar.
class Repositorio {
  Repositorio(this.bd);

  final BaseDatos bd;

  String get _uid {
    final id = bd.usuarioId;
    if (id == null) {
      throw const ErrorDatos('Tu sesión expiró. Inicia sesión otra vez.');
    }
    return id;
  }

  // ---------------- Sesión ----------------

  Future<bool> registrar({
    required String nombre,
    required String correo,
    required String contrasena,
    required String municipio,
  }) =>
      bd.registrar(
        correo: correo,
        contrasena: contrasena,
        datos: {'nombre': nombre, 'municipio': municipio},
      );

  Future<void> iniciarSesion(String correo, String contrasena) =>
      bd.iniciarSesion(correo, contrasena);

  Future<void> cerrarSesion() => bd.cerrarSesion();

  Future<void> recuperarAcceso(String correo) => bd.recuperarAcceso(correo);

  Future<void> eliminarCuenta() async {
    await bd.rpc('eliminar_mi_cuenta', {});
    try {
      await bd.cerrarSesion();
    } on ErrorDatos {
      // La cuenta ya no existe; cerrar la sesión local puede fallar.
    }
  }

  // ---------------- Carga ----------------

  /// Lee todas las tablas del usuario (RLS filtra lo ajeno).
  Future<Map<String, List<Map<String, dynamic>>>> leerFilas() async {
    final resultados = await Future.wait(Tabla.todas.map(bd.leer));
    return {
      for (var i = 0; i < Tabla.todas.length; i++)
        Tabla.todas[i]: resultados[i],
    };
  }

  /// Prepara la cuenta: la primera vez que entra (sin semanas) crea las
  /// categorías base y la lista de control; y siempre se asegura de que
  /// haya una semana abierta. Devuelve true si creó algo.
  Future<bool> prepararCuenta(
      Map<String, List<Map<String, dynamic>>> filas, DateTime lunes) async {
    final hayAbierta = filas[Tabla.presupuestos]!
        .any((p) => p['estado'] != EstadoPresupuesto.cerrado.codigo);
    if (hayAbierta) return false;
    final uid = _uid;
    if (filas[Tabla.presupuestos]!.isNotEmpty) {
      await _crearSemana(uid, lunes);
      return true;
    }
    if (filas[Tabla.perfiles]!.isEmpty) {
      // Respaldo por si el trigger de registro no existe en el proyecto.
      await bd.upsert(
          Tabla.perfiles,
          [
            {'id': uid, 'nombre': 'Estudiante'},
          ],
          'id');
    }
    if (filas[Tabla.categorias]!.isEmpty) {
      await bd.insertar(Tabla.categorias, [
        for (final (nombre, icono, color, hormiga) in categoriasBase)
          {
            'usuario_id': uid,
            'nombre': nombre,
            'icono': icono,
            'color': colorAHex(coloresCategoria[color]),
            'es_hormiga_por_defecto': hormiga,
          },
      ]);
    }
    if (filas[Tabla.lista]!.isEmpty) {
      await bd.insertar(Tabla.lista, [
        for (final t in listaBase) {'usuario_id': uid, 'texto': t},
      ]);
    }
    await _crearSemana(uid, lunes);
    return true;
  }

  Future<void> _crearSemana(String uid, DateTime lunes) =>
      bd.insertar(Tabla.presupuestos, [
        {
          'usuario_id': uid,
          'fecha_inicio': fechaSql(lunes),
          'fecha_fin': fechaSql(lunes.add(const Duration(days: 6))),
          'ingreso_cent': 0,
          'estado': EstadoPresupuesto.borrador.codigo,
        },
      ]);

  /// Reinicia toda la lista de control en una sola operación.
  Future<void> reiniciarLista(List<ElementoLista> lista) => bd.upsert(
        Tabla.lista,
        [
          for (final e in lista)
            {'id': e.id, 'usuario_id': _uid, 'texto': e.texto, 'hecho': false},
        ],
        'id',
      );

  /// Convierte las filas leídas (de Supabase o de la caché) a modelos.
  static DatosUsuario interpretar(
    Map<String, List<Map<String, dynamic>>> filas, {
    required String usuarioId,
    required String correo,
  }) {
    final perfil = filas[Tabla.perfiles]!.isEmpty
        ? <String, dynamic>{}
        : filas[Tabla.perfiles]!.first;

    // Categorías: primero las base en su orden, luego las demás por nombre.
    final categorias = [
      for (final f in filas[Tabla.categorias]!)
        Categoria(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          icono: iconoDeClave(f['icono'] as String?),
          color: colorDeHex(f['color'] as String?),
          esHormigaPorDefecto: f['es_hormiga_por_defecto'] == true,
          activa: f['activa'] != false,
        ),
    ];
    int orden(Categoria c) {
      final i = categoriasBase.indexWhere((b) => b.$1 == c.nombre);
      return i < 0 ? categoriasBase.length : i;
    }

    categorias.sort((a, b) {
      final o = orden(a).compareTo(orden(b));
      return o != 0
          ? o
          : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
    });

    final fijos = [
      for (final f in filas[Tabla.fijos]!)
        GastoFijo(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          montoCent: _entero(f['monto_cent']),
          periodicidad: porCodigo(Periodicidad.values,
              f['periodicidad'] as String?, Periodicidad.otra),
          diaCobro: _entero(f['dia_cobro']),
          activo: f['activo'] != false,
        ),
    ]..sort((a, b) => a.nombre.compareTo(b.nombre));

    Gasto gasto(Map<String, dynamic> f) => Gasto(
          id: f['id'] as String,
          concepto: f['concepto'] as String,
          montoCent: _entero(f['monto_cent']),
          categoriaId: f['categoria_id'] as String,
          fecha: instanteDeSql(f['fecha']),
          esHormiga: f['es_hormiga'] == true,
        );

    Actividad actividad(Map<String, dynamic> f) => Actividad(
          id: f['id'] as String,
          nombre: f['nombre'] as String,
          dia: fechaDeSql(f['dia']).weekday,
          planeadoCent: _entero(f['monto_planeado_cent']),
          categoriaId: f['categoria_id'] as String,
          estado: porCodigo(EstadoActividad.values, f['estado'] as String?,
              EstadoActividad.pendiente),
          realCent: _enteroONulo(f['monto_real_cent']),
          fechaRealizada: f['fecha_realizada'] == null
              ? null
              : instanteDeSql(f['fecha_realizada']),
          esHormiga: f['es_hormiga'] == true,
        );

    List<Gasto> gastosDe(String presupuestoId) => [
          for (final f in filas[Tabla.gastos]!)
            if (f['presupuesto_id'] == presupuestoId) gasto(f),
        ]..sort((a, b) => b.fecha.compareTo(a.fecha));

    // Las actividades se ordenan por su fecha dentro de la semana.
    List<Actividad> actividadesDe(String presupuestoId) {
      final propias = filas[Tabla.actividades]!
          .where((f) => f['presupuesto_id'] == presupuestoId)
          .toList()
        ..sort((a, b) => fechaDeSql(a['dia']).compareTo(fechaDeSql(b['dia'])));
      return [for (final f in propias) actividad(f)];
    }

    SemanaAbierta? semana;
    final historial = <SemanaCerrada>[];
    final presupuestos = [...filas[Tabla.presupuestos]!]..sort((a, b) =>
        fechaDeSql(b['fecha_inicio']).compareTo(fechaDeSql(a['fecha_inicio'])));
    for (final p in presupuestos) {
      final id = p['id'] as String;
      final estado = porCodigo(EstadoPresupuesto.values, p['estado'] as String?,
          EstadoPresupuesto.borrador);
      if (estado != EstadoPresupuesto.cerrado) {
        semana ??= SemanaAbierta(
          id: id,
          inicio: fechaDeSql(p['fecha_inicio']),
          ingresoCent: _entero(p['ingreso_cent']),
          estado: estado,
        );
        continue;
      }
      final r = Map<String, dynamic>.from(p['resumen'] as Map? ?? {});
      int n(String k) => _enteroONulo(r[k]) ?? 0;
      historial.add(SemanaCerrada(
        id: id,
        inicio: fechaDeSql(p['fecha_inicio']),
        fin: fechaDeSql(p['fecha_fin']),
        ingresoCent:
            _enteroONulo(r['ingreso_cent']) ?? _entero(p['ingreso_cent']),
        fijosCent: n('fijos_cent'),
        reservaAhorroCent: n('reserva_ahorro_cent'),
        planeadoCent: n('planeado_cent'),
        gastadoCent: n('gastado_cent'),
        hormigaCent: n('hormiga_cent'),
        porCategoriaCent: {
          for (final e in (r['por_categoria_cent'] as Map? ?? {}).entries)
            e.key.toString(): _entero(e.value),
        },
        pendientes: n('pendientes'),
        realizadas: n('realizadas'),
        omitidas: n('omitidas'),
        gastos: gastosDe(id),
        actividades: actividadesDe(id),
        nombresCategoria: {
          for (final e in (r['nombres_categoria'] as Map? ?? {}).entries)
            e.key.toString(): e.value.toString(),
        },
      ));
    }

    // Meta activa más reciente y sus movimientos.
    final metas = filas[Tabla.metas]!
        .where((m) => m['activa'] != false)
        .toList()
      ..sort((a, b) => fechaDeSql(b['fecha_inicio'])
          .compareTo(fechaDeSql(a['fecha_inicio'])));
    MetaAhorro? meta;
    if (metas.isNotEmpty) {
      final m = metas.first;
      meta = MetaAhorro(
        id: m['id'] as String,
        nombre: m['nombre'] as String,
        montoMetaCent: _enteroONulo(m['monto_meta_cent']),
        porcentajeAhorro: m['porcentaje_ahorro'] == null
            ? null
            : double.parse(m['porcentaje_ahorro'].toString()),
        fechaInicio: fechaDeSql(m['fecha_inicio']),
        activa: true,
      );
    }
    final movimientos = [
      for (final f in filas[Tabla.movimientos]!)
        if (meta != null && f['meta_id'] == meta.id)
          MovimientoAhorro(
            id: f['id'] as String,
            metaId: f['meta_id'] as String,
            tipo: porCodigo(TipoMovimiento.values, f['tipo'] as String?,
                TipoMovimiento.aportacion),
            montoCent: _entero(f['monto_cent']),
            fecha: instanteDeSql(f['fecha']),
            nota: (f['nota'] ?? '') as String,
          ),
    ]..sort((a, b) => b.fecha.compareTo(a.fecha));

    final recordatorios = {for (final t in TipoRecordatorio.values) t: false};
    var hora = const TimeOfDay(hour: 20, minute: 0);
    for (final f in filas[Tabla.recordatorios]!) {
      final t = TipoRecordatorio.values
          .where((x) => x.codigo == f['tipo'])
          .firstOrNull;
      if (t != null) recordatorios[t] = f['activo'] == true;
      hora = _horaDeSql(f['hora']);
    }

    return DatosUsuario(
      usuario: Usuario(
        id: usuarioId,
        nombre: (perfil['nombre'] ?? 'Estudiante') as String,
        correo: correo,
        municipio: (perfil['municipio'] ?? 'Otro') as String,
        moneda: (perfil['moneda'] ?? 'MXN') as String,
        fechaRegistro: perfil['fecha_registro'] == null
            ? null
            : instanteDeSql(perfil['fecha_registro']),
      ),
      umbralHormigaCent: _enteroONulo(perfil['umbral_hormiga_cent']) ?? 0,
      categorias: categorias,
      fijos: fijos,
      semana: semana,
      gastos: semana == null ? [] : gastosDe(semana.id),
      actividades: semana == null ? [] : actividadesDe(semana.id),
      meta: meta,
      movimientos: movimientos,
      lista: [
        for (final f in filas[Tabla.lista]!)
          ElementoLista(
            id: f['id'] as String,
            texto: f['texto'] as String,
            hecho: f['hecho'] == true,
          ),
      ],
      historial: historial,
      recordatorios: recordatorios,
      hora: hora,
    );
  }

  // ---------------- Perfil ----------------

  Future<void> guardarUmbralHormiga(int cent) =>
      bd.actualizar(Tabla.perfiles, _uid, {'umbral_hormiga_cent': cent});

  // ---------------- Semana ----------------

  Future<void> guardarIngreso(String presupuestoId, int ingresoCent) =>
      bd.actualizar(Tabla.presupuestos, presupuestoId, {
        'ingreso_cent': ingresoCent,
        'estado': (ingresoCent > 0
                ? EstadoPresupuesto.activo
                : EstadoPresupuesto.borrador)
            .codigo,
      });

  Future<void> moverSemana(String presupuestoId, DateTime inicio) => bd.rpc(
      'mover_semana',
      {'p_presupuesto_id': presupuestoId, 'p_inicio': fechaSql(inicio)});

  /// Cierra la semana en una sola operación (función SQL) y devuelve el id
  /// de la semana nueva.
  Future<String> cerrarSemana(String presupuestoId,
      Map<String, dynamic> resumen, int nuevoIngresoCent) async {
    final r = await bd.rpc('cerrar_semana', {
      'p_presupuesto_id': presupuestoId,
      'p_resumen': resumen,
      'p_nuevo_ingreso_cent': nuevoIngresoCent,
    });
    return r.toString();
  }

  // ---------------- Categorías ----------------

  Map<String, dynamic> _filaCategoria(
          String nombre, IconData icono, Color color, bool hormiga) =>
      {
        'nombre': nombre,
        'icono': claveDeIcono(icono),
        'color': colorAHex(color),
        'es_hormiga_por_defecto': hormiga,
      };

  Future<String> crearCategoria(
      String nombre, IconData icono, Color color, bool hormiga) async {
    final r = await bd.insertar(Tabla.categorias, [
      {'usuario_id': _uid, ..._filaCategoria(nombre, icono, color, hormiga)},
    ]);
    return r.single['id'] as String;
  }

  Future<void> editarCategoria(String id, String nombre, IconData icono,
          Color color, bool hormiga) =>
      bd.actualizar(
          Tabla.categorias, id, _filaCategoria(nombre, icono, color, hormiga));

  Future<void> activarCategoria(String id, bool activa) =>
      bd.actualizar(Tabla.categorias, id, {'activa': activa});

  /// Reasigna (opcional) y desactiva en una sola operación (función SQL).
  Future<void> desactivarCategoria(
          String id, String? reasignarA, String? presupuestoId) =>
      bd.rpc('reasignar_categoria', {
        'p_origen': id,
        'p_destino': reasignarA,
        'p_presupuesto_id': presupuestoId,
      });

  Future<void> eliminarCategoria(String id) => bd.borrar(Tabla.categorias, id);

  // ---------------- Gastos ----------------

  Future<String> crearGasto(String presupuestoId, String concepto,
      int montoCent, String categoriaId, DateTime fecha, bool hormiga) async {
    final r = await bd.insertar(Tabla.gastos, [
      {
        'presupuesto_id': presupuestoId,
        'categoria_id': categoriaId,
        'concepto': concepto,
        'monto_cent': montoCent,
        'fecha': instanteSql(fecha),
        'es_hormiga': hormiga,
      },
    ]);
    return r.single['id'] as String;
  }

  Future<void> eliminarGasto(String id) => bd.borrar(Tabla.gastos, id);

  // ---------------- Actividades ----------------

  Map<String, dynamic> filaActividad(Actividad a, DateTime inicioSemana) => {
        'categoria_id': a.categoriaId,
        'nombre': a.nombre,
        'monto_planeado_cent': a.planeadoCent,
        'dia': fechaSql(fechaDelDia(inicioSemana, a.dia)),
        'estado': a.estado.codigo,
        'monto_real_cent': a.realizada ? a.realCent : null,
        'fecha_realizada':
            a.fechaRealizada == null ? null : instanteSql(a.fechaRealizada!),
        'es_hormiga': a.esHormiga,
      };

  Future<String> crearActividad(
      String presupuestoId, Actividad a, DateTime inicioSemana) async {
    final r = await bd.insertar(Tabla.actividades, [
      {'presupuesto_id': presupuestoId, ...filaActividad(a, inicioSemana)},
    ]);
    return r.single['id'] as String;
  }

  Future<void> guardarActividad(Actividad a, DateTime inicioSemana) =>
      bd.actualizar(Tabla.actividades, a.id, filaActividad(a, inicioSemana));

  Future<void> eliminarActividad(String id) => bd.borrar(Tabla.actividades, id);

  // ---------------- Gastos fijos ----------------

  Map<String, dynamic> _filaFijo(
          String nombre, int montoCent, Periodicidad p, int dia) =>
      {
        'nombre': nombre,
        'monto_cent': montoCent,
        'periodicidad': p.codigo,
        'dia_cobro': dia,
      };

  Future<String> crearFijo(
      String nombre, int montoCent, Periodicidad p, int dia) async {
    final r = await bd.insertar(Tabla.fijos, [
      {'usuario_id': _uid, ..._filaFijo(nombre, montoCent, p, dia)},
    ]);
    return r.single['id'] as String;
  }

  Future<void> editarFijo(
          String id, String nombre, int montoCent, Periodicidad p, int dia) =>
      bd.actualizar(Tabla.fijos, id, _filaFijo(nombre, montoCent, p, dia));

  Future<void> activarFijo(String id, bool activo) =>
      bd.actualizar(Tabla.fijos, id, {'activo': activo});

  Future<void> eliminarFijo(String id) => bd.borrar(Tabla.fijos, id);

  // ---------------- Ahorro ----------------

  Future<String> crearMeta(String nombre, int? montoMetaCent,
      double? porcentaje, DateTime inicio) async {
    final r = await bd.insertar(Tabla.metas, [
      {
        'usuario_id': _uid,
        'nombre': nombre,
        'monto_meta_cent': montoMetaCent,
        'porcentaje_ahorro': porcentaje,
        'fecha_inicio': fechaSql(inicio),
      },
    ]);
    return r.single['id'] as String;
  }

  Future<void> editarMeta(
          String id, String nombre, int? montoMetaCent, double? porcentaje) =>
      bd.actualizar(Tabla.metas, id, {
        'nombre': nombre,
        'monto_meta_cent': montoMetaCent,
        'porcentaje_ahorro': porcentaje,
      });

  /// Borra la meta; sus movimientos se borran en cascada.
  Future<void> eliminarMeta(String id) => bd.borrar(Tabla.metas, id);

  Future<String> crearMovimiento(String metaId, TipoMovimiento tipo,
      int montoCent, DateTime fecha, String nota) async {
    final r = await bd.insertar(Tabla.movimientos, [
      {
        'meta_id': metaId,
        'tipo': tipo.codigo,
        'monto_cent': montoCent,
        'fecha': instanteSql(fecha),
        'nota': nota,
      },
    ]);
    return r.single['id'] as String;
  }

  // ---------------- Recordatorios ----------------

  Future<void> guardarRecordatorios(
          Map<TipoRecordatorio, bool> activos, TimeOfDay hora) =>
      bd.upsert(
        Tabla.recordatorios,
        [
          for (final t in TipoRecordatorio.values)
            {
              'usuario_id': _uid,
              'tipo': t.codigo,
              'activo': activos[t] ?? false,
              'hora': _hora(hora),
            },
        ],
        'usuario_id,tipo',
      );

  // ---------------- Lista de control ----------------

  Future<String> crearElemento(String texto) async {
    final r = await bd.insertar(Tabla.lista, [
      {'usuario_id': _uid, 'texto': texto},
    ]);
    return r.single['id'] as String;
  }

  Future<void> marcarElemento(String id, bool hecho) =>
      bd.actualizar(Tabla.lista, id, {'hecho': hecho});

  Future<void> eliminarElemento(String id) => bd.borrar(Tabla.lista, id);
}
