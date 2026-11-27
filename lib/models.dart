import 'package:flutter/material.dart';

/// Los importes se guardan en centavos (int) para no usar coma flotante
/// en los cálculos de dinero. Los id son uuid (texto) generados por la base.

const List<String> diasSemana = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

const List<String> municipios = [
  'Dolores Hidalgo C.I.N.',
  'San Miguel de Allende',
  'San Luis de la Paz',
  'San Diego de la Unión',
  'San Felipe',
  'Doctor Mora',
  'Victoria',
  'Xichú',
  'Otro',
];

/// [codigo] es el valor del enum en la base de datos.
enum EstadoPresupuesto {
  borrador('Borrador', 'BORRADOR'),
  activo('Activo', 'ACTIVO'),
  cerrado('Cerrado', 'CERRADO');

  const EstadoPresupuesto(this.nombre, this.codigo);
  final String nombre;
  final String codigo;
}

enum EstadoActividad {
  pendiente('Pendiente', 'PENDIENTE'),
  realizada('Realizada', 'REALIZADA'),
  omitida('Omitida', 'OMITIDA');

  const EstadoActividad(this.nombre, this.codigo);
  final String nombre;
  final String codigo;
}

enum Periodicidad {
  semanal('Semanal', 'SEMANAL'),
  quincenal('Quincenal', 'QUINCENAL'),
  mensual('Mensual', 'MENSUAL'),
  otra('Otra', 'OTRA');

  const Periodicidad(this.nombre, this.codigo);
  final String nombre;
  final String codigo;
}

enum TipoMovimiento {
  aportacion('Aportación', 'APORTACION'),
  retiro('Retiro', 'RETIRO');

  const TipoMovimiento(this.nombre, this.codigo);
  final String nombre;
  final String codigo;
}

enum TipoRecordatorio {
  gasto('Gastos pendientes', 'GASTO'),
  presupuesto('Presupuesto por agotarse', 'PRESUPUESTO'),
  ahorro('Cierre de semana y ahorro', 'AHORRO');

  const TipoRecordatorio(this.nombre, this.codigo);
  final String nombre;
  final String codigo;
}

/// Busca el valor de un enum por su código de la base de datos.
T porCodigo<T extends Enum>(List<T> valores, String? codigo, T siNo) {
  for (final v in valores) {
    if ((v as dynamic).codigo == codigo) return v;
  }
  return siNo;
}

/// Iconos de categoría. En la base se guarda la clave (texto).
const Map<String, IconData> iconosPorClave = {
  'restaurant': Icons.restaurant,
  'directions_bus': Icons.directions_bus,
  'home_work': Icons.home_work_outlined,
  'school': Icons.school_outlined,
  'sports_esports': Icons.sports_esports_outlined,
  'category': Icons.category_outlined,
  'local_cafe': Icons.local_cafe_outlined,
  'shopping_bag': Icons.shopping_bag_outlined,
  'phone_android': Icons.phone_android,
  'local_hospital': Icons.local_hospital_outlined,
};

final List<IconData> iconosCategoria = iconosPorClave.values.toList();

IconData iconoDeClave(String? clave) =>
    iconosPorClave[clave] ?? Icons.category_outlined;

String claveDeIcono(IconData icono) => iconosPorClave.entries
    .firstWhere((e) => e.value == icono,
        orElse: () => const MapEntry('category', Icons.category_outlined))
    .key;

const List<Color> coloresCategoria = [
  Color(0xFFE08A3C),
  Color(0xFF5B8FC9),
  Color(0xFF7A62C9),
  Color(0xFF2E9E6B),
  Color(0xFFD1578C),
  Color(0xFF8A94A6),
];

/// Color a texto '#RRGGBB' y de regreso.
String colorAHex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color colorDeHex(String? hex) {
  final limpio = (hex ?? '').replaceFirst('#', '');
  final v = int.tryParse(limpio, radix: 16);
  return v == null || limpio.length != 6
      ? coloresCategoria.last
      : Color(0xFF000000 | v);
}

class Categoria {
  Categoria({
    required this.id,
    required this.nombre,
    required this.icono,
    required this.color,
    this.esHormigaPorDefecto = false,
    this.activa = true,
  });

  final String id;
  String nombre;
  IconData icono;
  Color color;
  bool esHormigaPorDefecto;
  bool activa;
}

class Gasto {
  Gasto({
    required this.id,
    required this.concepto,
    required this.montoCent,
    required this.categoriaId,
    required this.fecha,
    this.esHormiga = false,
  });

  final String id;
  final String concepto;
  final int montoCent;
  final String categoriaId;
  final DateTime fecha;
  final bool esHormiga;

  Gasto copyWith({String? categoriaId}) => Gasto(
        id: id,
        concepto: concepto,
        montoCent: montoCent,
        categoriaId: categoriaId ?? this.categoriaId,
        fecha: fecha,
        esHormiga: esHormiga,
      );
}

class Actividad {
  Actividad({
    required this.id,
    required this.nombre,
    required this.dia,
    required this.planeadoCent,
    required this.categoriaId,
    this.estado = EstadoActividad.pendiente,
    this.realCent,
    this.fechaRealizada,
    this.esHormiga = false,
  });

  final String id;
  String nombre;

  /// 1 = lunes ... 7 = domingo (igual que DateTime.weekday).
  int dia;
  int planeadoCent;
  String categoriaId;
  EstadoActividad estado;

  /// Monto realmente gastado. Se guarda aparte del monto planeado.
  int? realCent;
  DateTime? fechaRealizada;
  bool esHormiga;

  bool get realizada => estado == EstadoActividad.realizada;

  Actividad copia() => Actividad(
        id: id,
        nombre: nombre,
        dia: dia,
        planeadoCent: planeadoCent,
        categoriaId: categoriaId,
        estado: estado,
        realCent: realCent,
        fechaRealizada: fechaRealizada,
        esHormiga: esHormiga,
      );
}

class GastoFijo {
  GastoFijo({
    required this.id,
    required this.nombre,
    required this.montoCent,
    required this.periodicidad,
    required this.diaCobro,
    this.activo = true,
  });

  final String id;
  String nombre;
  int montoCent;
  Periodicidad periodicidad;

  /// Semanal: día de la semana (1-7). Quincenal y mensual: día del mes.
  int diaCobro;
  bool activo;

  /// Un gasto fijo cuenta solo en las semanas a las que corresponde.
  bool aplicaEn(DateTime inicio, DateTime fin) {
    switch (periodicidad) {
      case Periodicidad.semanal:
        return true;
      case Periodicidad.mensual:
        return _hayDiaDelMes(inicio, fin, [diaCobro]);
      case Periodicidad.quincenal:
        return _hayDiaDelMes(inicio, fin, [diaCobro, diaCobro + 15]);
      case Periodicidad.otra:
        // Sin regla automática: se cuenta mientras esté activo.
        return true;
    }
  }

  bool _hayDiaDelMes(DateTime inicio, DateTime fin, List<int> dias) {
    var d = DateTime(inicio.year, inicio.month, inicio.day);
    final ultimo = DateTime(fin.year, fin.month, fin.day);
    while (!d.isAfter(ultimo)) {
      if (dias.contains(d.day)) return true;
      d = d.add(const Duration(days: 1));
    }
    return false;
  }
}

class MetaAhorro {
  MetaAhorro({
    required this.id,
    required this.nombre,
    this.montoMetaCent,
    this.porcentajeAhorro,
    required this.fechaInicio,
    this.activa = true,
  });

  final String id;
  String nombre;

  /// Monto objetivo (opcional).
  int? montoMetaCent;

  /// Porcentaje del dinero libre que se reserva cada semana (opcional).
  /// Es un porcentaje, no dinero.
  double? porcentajeAhorro;
  final DateTime fechaInicio;
  bool activa;
}

class MovimientoAhorro {
  MovimientoAhorro({
    required this.id,
    required this.metaId,
    required this.tipo,
    required this.montoCent,
    required this.fecha,
    this.nota = '',
  });

  final String id;
  final String metaId;
  final TipoMovimiento tipo;
  final int montoCent;
  final DateTime fecha;
  final String nota;
}

class ElementoLista {
  ElementoLista({required this.id, required this.texto, this.hecho = false});

  final String id;
  final String texto;
  bool hecho;
}

/// Datos del perfil. La contraseña no vive en la app: la maneja
/// Supabase Auth.
class Usuario {
  Usuario({
    required this.id,
    required this.nombre,
    required this.correo,
    required this.municipio,
    this.moneda = 'MXN',
    DateTime? fechaRegistro,
  }) : fechaRegistro = fechaRegistro ?? DateTime.now();

  final String id;
  final String nombre;
  final String correo;
  final String municipio;
  final String moneda;
  final DateTime fechaRegistro;
}

/// Una semana ya cerrada. Los totales vienen del resumen congelado al
/// cerrar; no cambian aunque luego se editen categorías o gastos fijos.
class SemanaCerrada {
  SemanaCerrada({
    required this.id,
    required this.inicio,
    required this.fin,
    required this.ingresoCent,
    required this.fijosCent,
    required this.reservaAhorroCent,
    required this.planeadoCent,
    required this.gastadoCent,
    required this.hormigaCent,
    required this.porCategoriaCent,
    required this.pendientes,
    required this.realizadas,
    required this.omitidas,
    required this.gastos,
    required this.actividades,
    required this.nombresCategoria,
  });

  final String id;
  final DateTime inicio;
  final DateTime fin;
  final int ingresoCent;
  final int fijosCent;
  final int reservaAhorroCent;
  final int planeadoCent;
  final int gastadoCent;
  final int hormigaCent;

  /// id de categoría -> centavos gastados.
  final Map<String, int> porCategoriaCent;
  final int pendientes;
  final int realizadas;
  final int omitidas;
  final List<Gasto> gastos;
  final List<Actividad> actividades;

  /// id de categoría -> nombre al momento del cierre.
  final Map<String, String> nombresCategoria;

  EstadoPresupuesto get estado => EstadoPresupuesto.cerrado;

  int get ahorroLogradoCent {
    final sobrante = ingresoCent - fijosCent - reservaAhorroCent - gastadoCent;
    return reservaAhorroCent + (sobrante > 0 ? sobrante : 0);
  }

  /// Resumen que se guarda en presupuestos_semanales.resumen (jsonb).
  /// Todos los importes en centavos enteros.
  Map<String, dynamic> resumenJson() => {
        'ingreso_cent': ingresoCent,
        'fijos_cent': fijosCent,
        'reserva_ahorro_cent': reservaAhorroCent,
        'planeado_cent': planeadoCent,
        'gastado_cent': gastadoCent,
        'hormiga_cent': hormigaCent,
        'ahorro_logrado_cent': ahorroLogradoCent,
        'por_categoria_cent': porCategoriaCent,
        'nombres_categoria': nombresCategoria,
        'pendientes': pendientes,
        'realizadas': realizadas,
        'omitidas': omitidas,
      };
}
