import 'package:flutter_test/flutter_test.dart';

import 'package:gasta_bien/app_state.dart';
import 'package:gasta_bien/main.dart';
import 'package:gasta_bien/models.dart';

import 'fakes/sesion_de_prueba.dart';

void main() {
  testWidgets('el splash lleva a la pantalla de bienvenida', (tester) async {
    // Sin sesión de Supabase (base falsa, sin internet).
    estado = estadoSinSesion();
    await tester.pumpWidget(
      const GastaBienApp(duracionSplash: Duration(milliseconds: 50)),
    );
    expect(find.text('GASTA BIEN'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('GASTA BIEN'), findsOneWidget);
    expect(find.text('Comenzar'), findsOneWidget);
  });

  group('reglas de dinero', () {
    test('el saldo descuenta gastos fijos y gasto real', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      await s.agregarFijo('Internet', 20000, Periodicidad.semanal, 1);
      await s.agregarGasto('Comida', 15050, s.categoriasActivas.first.id);

      expect(s.dineroLibreCent, 80000);
      expect(s.gastadoCent, 15050);
      expect(s.disponibleCent, 64950);
    });

    test('los centavos no acumulan error de coma flotante', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(10);
      final cat = s.categoriasActivas.first.id;
      for (var i = 0; i < 10; i++) {
        await s.agregarGasto('Moneda', aCentavos(0.1), cat);
      }
      expect(s.gastadoCent, 100);
      expect(s.disponibleCent, 900);
    });

    // Antes: "la contraseña se guarda como hash y valida bien". Con
    // Supabase Auth la app ya no guarda ni hash ni contraseña.
    test('la contraseña no se guarda en la app y el acceso valida bien',
        () async {
      final (s, bd) = await nuevaSesion(contrasena: 'secreta123');
      expect(bd.contrasenasDeAuth, contains('secreta123')); // solo en Auth
      final exportado = await s.exportarDatos();
      expect(exportado, isNot(contains('secreta123')));

      await s.cerrarSesion();
      expect(await s.iniciarSesion('ana@correo.com', 'mala'), Acceso.error);
      expect(await s.iniciarSesion('ANA@correo.com', 'secreta123'),
          isNot(Acceso.error));
    });

    test('actividad realizada guarda el monto real aparte del planeado',
        () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(500);
      final cat = s.categoriasActivas.first.id;
      await s.agregarActividad('Tacos', 3, 8000, cat);
      final a = s.actividades.first;
      await s.marcarActividad(a.id, EstadoActividad.realizada, realCent: 9500);

      expect(a.planeadoCent, 8000);
      expect(a.realCent, 9500);
      expect(s.gastadoCent, 9500);
    });

    test('un gasto hormiga se detecta por marca, categoría o umbral', () async {
      final (s, _) = await nuevaSesion();
      final comida = s.categorias.first.id;
      final antojos = s.categorias.firstWhere((c) => c.esHormigaPorDefecto).id;

      await s.agregarGasto('Cena', 20000, comida);
      await s.agregarGasto('Café', 3000, antojos);
      await s.agregarGasto('Dulce', 1500, comida, hormiga: true);
      await s.definirUmbralHormiga(2000);
      await s.agregarGasto('Chicle', 1000, comida);

      expect(s.gastosHormiga.length, 3);
      expect(s.hormigaCent, 3000 + 1500 + 1000);
    });

    test('cerrar la semana conserva el historial y reinicia la semana',
        () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      await s.agregarGasto('Despensa', 30000, s.categoriasActivas.first.id);
      final inicio = s.inicioSemana;

      await s.cerrarSemana();

      expect(s.historial.length, 1);
      expect(s.historial.first.gastadoCent, 30000);
      expect(s.gastos, isEmpty);
      expect(s.inicioSemana, inicio.add(const Duration(days: 7)));
    });

    test('una categoría con gastos históricos no se puede eliminar', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(500);
      final cat = s.categoriasActivas.first.id;
      await s.agregarGasto('Algo', 1000, cat);
      await s.cerrarSemana();

      expect(await s.eliminarCategoria(cat), isFalse);
    });

    test('un retiro no puede pasar de lo ahorrado', () async {
      final (s, _) = await nuevaSesion();
      await s.guardarMeta('Viaje', montoMetaCent: 100000);
      await s.registrarMovimiento(
          TipoMovimiento.aportacion, 5000, DateTime.now(), '');
      final error = await s.registrarMovimiento(
          TipoMovimiento.retiro, 9000, DateTime.now(), '');

      expect(error, isNotNull);
      expect(s.ahorradoCent, 5000);
    });
  });
}
