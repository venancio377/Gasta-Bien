import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:gasta_bien/app_state.dart';
import 'package:gasta_bien/data/base_datos.dart';
import 'package:gasta_bien/data/cache_local.dart';
import 'package:gasta_bien/data/repositorio.dart';
import 'package:gasta_bien/data/supabase_base_datos.dart';
import 'package:gasta_bien/main.dart';
import 'package:gasta_bien/models.dart';

import 'fakes/base_datos_fake.dart';
import 'fakes/sesion_de_prueba.dart';

/// Pruebas de la capa repositorio con una base falsa: no usan internet.
void main() {
  group('carga y guardado', () {
    test('el primer inicio crea categorías base, lista y semana en borrador',
        () async {
      final (s, bd) = await nuevaSesion();

      expect(bd.filas[Tabla.categorias]!.length, categoriasBase.length);
      expect(bd.filas[Tabla.lista]!.length, listaBase.length);
      expect(bd.filas[Tabla.presupuestos]!.single['estado'], 'BORRADOR');
      expect(s.usuario!.nombre, 'Ana');

      // Volver a cargar no duplica nada.
      await s.cargar();
      expect(bd.filas[Tabla.categorias]!.length, categoriasBase.length);
      expect(bd.filas[Tabla.presupuestos]!.length, 1);
    });

    test('los importes se guardan como enteros en centavos', () async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1250.5);
      await s.agregarGasto('Torta', 4550, s.categorias.first.id);

      final p = bd.filas[Tabla.presupuestos]!.single;
      expect(p['ingreso_cent'], isA<int>());
      expect(p['ingreso_cent'], 125050);
      expect(p['estado'], 'ACTIVO');
      expect(bd.filas[Tabla.gastos]!.single['monto_cent'], 4550);
    });

    test('reabrir la sesión recupera lo guardado', () async {
      final bd = BaseDatosFake();
      final (s, _) = await nuevaSesion(bd: bd);
      await s.definirPresupuesto(900);
      await s.agregarFijo('Internet', 10000, Periodicidad.semanal, 1);
      await s.guardarMeta('Laptop', montoMetaCent: 800000, porcentaje: 10);
      await s.registrarMovimiento(
          TipoMovimiento.aportacion, 3000, DateTime.now(), 'primera');
      await s.agregarActividad('Cine', 5, 9000, s.categorias.first.id);
      await s.definirUmbralHormiga(1500);
      await s.alternarRecordatorio(TipoRecordatorio.gasto, true);

      final otra = estadoSinSesion(bd: bd);
      expect(await otra.cargar(), Acceso.inicio);
      expect(otra.ingresoCent, 90000);
      expect(otra.fijosCent, 10000);
      expect(otra.meta!.porcentajeAhorro, 10);
      expect(otra.ahorradoCent, 3000);
      expect(otra.actividades.single.dia, 5);
      expect(otra.umbralHormigaCent, 1500);
      expect(otra.recordatorios[TipoRecordatorio.gasto], isTrue);
      expect(otra.disponibleCent, s.disponibleCent);
    });

    test('la actividad guarda su día como fecha dentro de la semana', () async {
      final (s, bd) = await nuevaSesion();
      await s.agregarActividad('Pasaje', 3, 5000, s.categorias.first.id);

      final dia = fechaDeSql(bd.filas[Tabla.actividades]!.single['dia']);
      expect(dia.weekday, 3);
      expect(dia.isBefore(s.inicioSemana), isFalse);
      expect(dia.isAfter(s.finSemana), isFalse);
    });

    test('cambiar el inicio de semana conserva el día de cada actividad',
        () async {
      final (s, bd) = await nuevaSesion();
      await s.agregarActividad('Pasaje', 2, 5000, s.categorias.first.id);
      final nuevoInicio = s.inicioSemana.add(const Duration(days: 2));

      expect(await s.definirInicioSemana(nuevoInicio), isTrue);

      final dia = fechaDeSql(bd.filas[Tabla.actividades]!.single['dia']);
      expect(dia.weekday, 2);
      expect(dia.isBefore(nuevoInicio), isFalse);
      expect(s.actividades.single.dia, 2);
    });
  });

  group('semana cerrada', () {
    test('cerrar guarda el resumen en jsonb y abre la siguiente', () async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      await s.agregarGasto('Despensa', 30000, s.categorias.first.id);

      expect(await s.cerrarSemana(nuevoIngresoCent: 80000), isTrue);

      final semanas = bd.filas[Tabla.presupuestos]!;
      final cerrada = semanas.firstWhere((p) => p['estado'] == 'CERRADO');
      final resumen = cerrada['resumen'] as Map;
      expect(resumen['gastado_cent'], 30000);
      expect(resumen['ingreso_cent'], 100000);
      final abierta = semanas.firstWhere((p) => p['estado'] != 'CERRADO');
      expect(abierta['ingreso_cent'], 80000);
      expect(s.ingresoCent, 80000);
    });

    test('los gastos de una semana cerrada no se pueden cambiar ni borrar',
        () async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      await s.agregarGasto('Despensa', 30000, s.categorias.first.id);
      final gastoId = s.gastos.single.id;
      await s.cerrarSemana();

      await expectLater(
        bd.actualizar(Tabla.gastos, gastoId, {'monto_cent': 1}),
        throwsA(isA<ErrorDatos>()
            .having((e) => e.mensaje, 'mensaje', contains('solo consulta'))),
      );
      await expectLater(
          bd.borrar(Tabla.gastos, gastoId), throwsA(isA<ErrorDatos>()));
      expect(bd.filas[Tabla.gastos]!.single['monto_cent'], 30000);
    });
  });

  group('errores de red', () {
    test('si falla un guardado, la app no queda a medias', () async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1000);

      bd.fallarEn = Tabla.gastos;
      final ok = await s.agregarGasto('Torta', 4000, s.categorias.first.id);

      expect(ok, isFalse);
      expect(s.gastos, isEmpty);
      expect(s.disponibleCent, 100000);
      expect(s.ultimoError, contains('conexión'));
    });

    test('si falla el cierre, la semana sigue abierta e intacta', () async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      await s.agregarGasto('Torta', 4000, s.categorias.first.id);
      final inicio = s.inicioSemana;

      bd.fallarEn = 'cerrar_semana';
      expect(await s.cerrarSemana(), isFalse);

      expect(s.historial, isEmpty);
      expect(s.gastos.length, 1);
      expect(s.inicioSemana, inicio);
      expect(bd.filas[Tabla.presupuestos]!.single['estado'], 'ACTIVO');
    });

    test('si falla editar una actividad, conserva sus valores', () async {
      final (s, bd) = await nuevaSesion();
      await s.agregarActividad('Cine', 5, 9000, s.categorias.first.id);
      final a = s.actividades.single;

      bd.fallarEn = Tabla.actividades;
      final ok = await s.marcarActividad(a.id, EstadoActividad.realizada,
          realCent: 12000);

      expect(ok, isFalse);
      expect(a.estado, EstadoActividad.pendiente);
      expect(a.realCent, isNull);
      expect(s.gastadoCent, 0);
    });

    test('sin red al abrir, muestra la última copia y no deja guardar',
        () async {
      final bd = BaseDatosFake();
      final cache = CacheMemoria();
      final (s, _) = await nuevaSesion(bd: bd, cache: cache);
      await s.definirPresupuesto(700);
      await s.agregarGasto('Torta', 4000, s.categorias.first.id);
      await s.cargar(); // deja la copia local al día

      bd.sinRed = true;
      final otra = estadoSinSesion(bd: bd, cache: cache);
      expect(await otra.cargar(), Acceso.inicio);
      expect(otra.sinConexion, isTrue);
      expect(otra.gastos.single.concepto, 'Torta');
      expect(otra.disponibleCent, 66000);

      expect(await otra.agregarGasto('Café', 2000, otra.categorias.first.id),
          isFalse);
      expect(otra.gastos.length, 1);
      expect(otra.ultimoError, contains('Sin conexión'));
    });

    test('sin red y sin copia local, avisa con un mensaje claro', () async {
      final bd = BaseDatosFake();
      await nuevaSesion(bd: bd);
      bd.sinRed = true;
      final otra = estadoSinSesion(bd: bd);

      expect(await otra.cargar(), Acceso.error);
      expect(otra.ultimoError,
          'No hay conexión con el servidor. Revisa tu internet e intenta de nuevo.');
    });
  });

  group('cuentas', () {
    test('cada usuario solo ve sus propios datos', () async {
      final bd = BaseDatosFake();
      final (ana, _) = await nuevaSesion(bd: bd);
      await ana.definirPresupuesto(1000);
      await ana.agregarGasto('Gasto de Ana', 5000, ana.categorias.first.id);
      await ana.cerrarSesion();

      final (beto, _) =
          await nuevaSesion(bd: bd, nombre: 'Beto', correo: 'beto@correo.com');
      expect(beto.gastos, isEmpty);
      expect(beto.usuario!.nombre, 'Beto');
      final visibles = await bd.leer(Tabla.gastos);
      expect(visibles, isEmpty);

      // Beto tampoco puede borrar un gasto de Ana aunque conozca su id.
      final idDeAna = bd.filas[Tabla.gastos]!.single['id'] as String;
      await expectLater(
          bd.borrar(Tabla.gastos, idDeAna), throwsA(isA<ErrorDatos>()));
    });

    test('si Supabase pide confirmar el correo, no entra todavía', () async {
      final bd = BaseDatosFake()..pedirConfirmacion = true;
      final s = estadoSinSesion(bd: bd);

      final acceso = await s.registrar(
          nombre: 'Ana',
          correo: 'ana@correo.com',
          contrasena: 'secreta123',
          municipio: municipios.first);

      expect(acceso, Acceso.confirmarCorreo);
      expect(s.haySesion, isFalse);
      expect(bd.filas[Tabla.perfiles]!.single['nombre'], 'Ana');
    });

    test('recuperar acceso pide el correo de restablecimiento', () async {
      final bd = BaseDatosFake();
      final s = estadoSinSesion(bd: bd);
      expect(await s.recuperarAcceso(' ana@correo.com '), isTrue);
      expect(bd.recuperaciones, ['ana@correo.com']);
    });

    test('eliminar la cuenta borra sus datos y no toca los de otros', () async {
      final bd = BaseDatosFake();
      final (beto, _) =
          await nuevaSesion(bd: bd, nombre: 'Beto', correo: 'beto@correo.com');
      await beto.cerrarSesion();
      final (ana, _) = await nuevaSesion(bd: bd);
      await ana.definirPresupuesto(1000);
      await ana.agregarGasto('Despensa', 3000, ana.categorias.first.id);
      await ana.cerrarSemana();
      final idAna = ana.usuario!.id;

      expect(await ana.eliminarCuenta(), isTrue);

      expect(ana.haySesion, isFalse);
      expect(ana.usuario, isNull);
      for (final t in Tabla.todas) {
        expect(
            bd.filas[t]!
                .where((f) => f['usuario_id'] == idAna || f['id'] == idAna),
            isEmpty,
            reason: t);
      }
      expect(bd.filas[Tabla.gastos], isEmpty);
      expect(bd.filas[Tabla.categorias]!.length, categoriasBase.length);
      expect(await ana.iniciarSesion('ana@correo.com', 'secreta123'),
          Acceso.error);
    });

    test('exportar lee las tablas del usuario desde la base', () async {
      final (s, _) = await nuevaSesion();
      await s.agregarGasto('Torta', 4000, s.categorias.first.id);

      final texto = await s.exportarDatos();

      expect(texto, contains('"gastos"'));
      expect(texto, contains('"monto_cent": 4000'));
      expect(texto, contains('ana@correo.com'));
    });
  });

  group('arranque', () {
    testWidgets('con sesión válida el splash continúa a Inicio',
        (tester) async {
      final (s, bd) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      estado = estadoSinSesion(bd: bd);
      await tester.pumpWidget(
        const GastaBienApp(duracionSplash: Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Saldo disponible'), findsOneWidget);
      expect(find.text('Comenzar'), findsNothing);
    });

    testWidgets('con sesión pero sin presupuesto va a Configuración',
        (tester) async {
      final (_, bd) = await nuevaSesion();
      estado = estadoSinSesion(bd: bd);
      await tester.pumpWidget(
        const GastaBienApp(duracionSplash: Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.text('Empezar'), findsOneWidget);
    });
  });

  group('llaves y mensajes', () {
    test('la app rechaza una llave secreta o vacía', () {
      expect(revisarLlaves('', ''), contains('Faltan'));
      expect(revisarLlaves('https://x.supabase.co', 'sb_secret_abc'),
          contains('SECRETA'));
      // JWT con role service_role (solo la parte del medio importa).
      const servicio =
          'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoic2VydmljZV9yb2xlIn0.firma';
      expect(revisarLlaves('https://x.supabase.co', servicio),
          contains('SECRETA'));
      const anon = 'eyJhbGciOiJIUzI1NiJ9.eyJyb2xlIjoiYW5vbiJ9.firma';
      expect(revisarLlaves('https://x.supabase.co', anon), isNull);
      expect(
          revisarLlaves('https://x.supabase.co', 'sb_publishable_abc'), isNull);
    });

    test('la app avisa si la llave no parece una llave pública de Supabase',
        () {
      expect(revisarLlaves('https://x.supabase.co', 'abc123'),
          contains('no parece'));
      expect(revisarLlaves('https://x.supabase.co', 'texto.con.puntos'),
          contains('no parece'));
    });

    test('los errores de Supabase se muestran en español', () {
      expect(
          traducirErrorAuth(const AuthException('Invalid login credentials',
                  code: 'invalid_credentials'))
              .mensaje,
          'Correo o contraseña incorrectos.');
      expect(
          traducirErrorPostgrest(const PostgrestException(
                  message: 'SEMANA_CERRADA: la semana está cerrada',
                  code: 'P0001'))
              .mensaje,
          contains('solo consulta'));
      expect(
          traducirErrorPostgrest(const PostgrestException(
                  message: 'duplicate key', code: '23505'))
              .mensaje,
          contains('Ya existe'));
      expect(esErrorDeRed(Exception('SocketException: Failed host lookup')),
          isTrue);
    });
  });
}
