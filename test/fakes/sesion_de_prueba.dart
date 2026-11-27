import 'package:gasta_bien/app_state.dart';
import 'package:gasta_bien/data/cache_local.dart';
import 'package:gasta_bien/data/repositorio.dart';
import 'package:gasta_bien/models.dart';

import 'base_datos_fake.dart';

/// AppState conectado a una base falsa en memoria (sin internet).
AppState estadoSinSesion({BaseDatosFake? bd, CacheLocal? cache}) => AppState(
      repositorio: Repositorio(bd ?? BaseDatosFake()),
      cache: cache ?? CacheMemoria(),
    );

/// Registra a una usuaria nueva y deja la sesión iniciada y cargada
/// (categorías base, lista de control y semana en borrador).
Future<(AppState, BaseDatosFake)> nuevaSesion({
  BaseDatosFake? bd,
  CacheLocal? cache,
  String nombre = 'Ana',
  String correo = 'ana@correo.com',
  String contrasena = 'secreta123',
}) async {
  final base = bd ?? BaseDatosFake();
  final s = estadoSinSesion(bd: base, cache: cache);
  final acceso = await s.registrar(
    nombre: nombre,
    correo: correo,
    contrasena: contrasena,
    municipio: municipios.first,
  );
  if (acceso != Acceso.configuracion) {
    throw StateError('No se pudo preparar la sesión de prueba: $acceso');
  }
  return (s, base);
}

/// Reemplaza el estado global que usan las pantallas por uno de prueba.
Future<BaseDatosFake> prepararEstadoGlobal() async {
  final (s, bd) = await nuevaSesion();
  estado = s;
  return bd;
}
