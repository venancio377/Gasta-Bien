import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gasta_bien/app_state.dart';
import 'package:gasta_bien/models.dart';
import 'package:gasta_bien/screens/budget_screen.dart';
import 'package:gasta_bien/screens/home_screen.dart';
import 'package:gasta_bien/screens/setup_screen.dart';
import 'package:gasta_bien/screens/welcome_screen.dart';
import 'package:gasta_bien/widgets/accesos.dart';

import 'fakes/sesion_de_prueba.dart';

void main() {
  // Cada prueba usa una sesión nueva sobre una base falsa (sin internet).
  setUp(() async {
    await prepararEstadoGlobal();
  });

  group('ronda 1: configuración inicial', () {
    testWidgets('muestra el dinero libre, las fechas y los gastos fijos',
        (tester) async {
      await estado.agregarFijo('Renta', 20000, Periodicidad.semanal, 1);
      await tester.pumpWidget(const MaterialApp(home: SetupScreen()));

      await tester.enterText(
          find.widgetWithText(TextFormField, 'Presupuesto semanal'), '1000');
      await tester.pump();

      expect(find.text('Dinero libre: \$800.00'), findsOneWidget);
      expect(find.text('Semana'), findsOneWidget);
      expect(find.text('Ver gastos fijos'), findsOneWidget);
    });

    testWidgets('la meta acepta monto, porcentaje o ambos', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SetupScreen()));
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Presupuesto semanal'), '1000');
      await tester.ensureVisible(find.text('Quiero una meta de ahorro'));
      await tester.tap(find.text('Quiero una meta de ahorro'));
      await tester.pump();

      expect(find.text('Monto'), findsOneWidget);
      expect(find.text('Porcentaje'), findsOneWidget);
      expect(find.text('Ambos'), findsOneWidget);

      await tester.ensureVisible(find.text('Porcentaje'));
      await tester.tap(find.text('Porcentaje'));
      await tester.pump();
      await tester.enterText(
          find.widgetWithText(TextFormField, '¿Para qué quieres ahorrar?'),
          'Laptop');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'Porcentaje del dinero libre'),
          '10');
      await tester.pump();
      expect(find.text('Se reservan \$100.00 cada semana'), findsOneWidget);

      await tester.ensureVisible(find.text('Empezar'));
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();

      expect(estado.meta?.porcentajeAhorro, 10);
      expect(estado.meta?.montoMetaCent, isNull);
    });
  });

  group('ronda 2: bienvenida', () {
    testWidgets('explica para qué sirve la app', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: WelcomeScreen()));
      expect(
        find.text('Te ayuda a planear y revisar tus gastos de cada semana.'),
        findsOneWidget,
      );
    });
  });

  group('ronda 3: editar actividad realizada', () {
    test('detecta cuando el cambio afecta el gasto real', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      final comida = s.categorias.first.id;
      final ocio = s.categorias.firstWhere((c) => c.nombre == 'Ocio').id;
      await s.agregarActividad('Cine', 5, 9000, comida);
      final a = s.actividades.first;

      // Pendiente: todavía no hay gasto real que cambiar.
      expect(s.cambioAfectaGastoReal(a.id, categoriaId: ocio, hormiga: false),
          isFalse);

      await s.marcarActividad(a.id, EstadoActividad.realizada, realCent: 10000);
      expect(
          s.cambioAfectaGastoReal(a.id,
              categoriaId: comida, hormiga: false, realCent: 10000),
          isFalse);
      expect(
          s.cambioAfectaGastoReal(a.id,
              categoriaId: comida, hormiga: false, realCent: 12000),
          isTrue);
      expect(s.cambioAfectaGastoReal(a.id, categoriaId: ocio, hormiga: false),
          isTrue);
      expect(s.cambioAfectaGastoReal(a.id, categoriaId: comida, hormiga: true),
          isTrue);
    });

    test('al editar se puede corregir el monto real', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      final comida = s.categorias.first.id;
      await s.agregarActividad('Cine', 5, 9000, comida);
      final a = s.actividades.first;
      await s.marcarActividad(a.id, EstadoActividad.realizada, realCent: 10000);

      await s.editarActividad(a.id, 'Cine', 5, 9000, comida, false,
          realCent: 12000);

      expect(a.planeadoCent, 9000);
      expect(s.gastadoCent, 12000);
    });
  });

  group('ronda 5: categorías', () {
    test('reasigna los gastos de la semana antes de desactivar', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      final comida = s.categorias.first.id;
      final otro = s.categorias.firstWhere((c) => c.nombre == 'Otro').id;
      await s.agregarGasto('Despensa vieja', 3000, comida);
      await s.cerrarSemana();
      await s.agregarGasto('Torta', 4000, comida);
      await s.agregarActividad('Cena', 2, 9000, comida);

      await s.desactivarCategoria(comida, reasignarA: otro);

      expect(s.gastos.single.categoriaId, otro);
      expect(s.actividades.single.categoriaId, otro);
      expect(s.categoriaPorId(comida).activa, isFalse);
      // La semana cerrada es de solo consulta: no cambia.
      expect(s.historial.single.gastos.single.categoriaId, comida);
    });

    test('los gastos de una categoría incluyen las semanas cerradas', () async {
      final (s, _) = await nuevaSesion();
      await s.definirPresupuesto(1000);
      final transporte =
          s.categorias.firstWhere((c) => c.nombre == 'Transporte').id;
      await s.agregarGasto('Pasaje ida', 5000, transporte);
      await s.cerrarSemana();
      await s.agregarGasto('Pasaje vuelta', 6000, transporte);

      final lista = s.gastosDeCategoria(transporte);

      expect(lista.length, 2);
      expect(lista.where((g) => g.semanaCerrada).single.nombre, 'Pasaje ida');
      expect(
          lista.where((g) => !g.semanaCerrada).single.nombre, 'Pasaje vuelta');
    });
  });

  group('ronda 4: navegación', () {
    const accesos = [
      'Gastos',
      'Actividades',
      'Categorías',
      'Gastos fijos',
      'Gastos hormiga',
    ];

    testWidgets('la barra inferior es Inicio, Historial, Ahorro y Perfil',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      final barra = find.byType(NavigationBar);
      for (final t in ['Inicio', 'Historial', 'Ahorro', 'Perfil']) {
        expect(
            find.descendant(of: barra, matching: find.text(t)), findsOneWidget);
      }
      for (final t in ['Gastos', 'Actividades', 'Más']) {
        expect(
            find.descendant(of: barra, matching: find.text(t)), findsNothing);
      }
    });

    testWidgets('Inicio tiene accesos a las pantallas de la semana',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      final zona = find.byType(AccesosSemana);
      expect(zona, findsOneWidget);
      for (final t in accesos) {
        expect(
            find.descendant(of: zona, matching: find.text(t)), findsOneWidget);
      }
    });

    testWidgets('Presupuesto semanal tiene los mismos accesos', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: BudgetScreen()));
      final zona = find.byType(AccesosSemana);
      await tester.scrollUntilVisible(zona, 200,
          scrollable: find.byType(Scrollable).first);
      for (final t in accesos) {
        expect(
            find.descendant(of: zona, matching: find.text(t)), findsOneWidget);
      }
    });
  });
}
