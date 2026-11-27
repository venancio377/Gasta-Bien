# Gasta Bien

App móvil en Flutter para que estudiantes foráneos planeen y revisen su presupuesto semanal.
Los datos se guardan en **Supabase** (PostgreSQL + Auth) con seguridad por filas (RLS).

- **Autor:** Jonathan Venancio Aguilar Hernandez · GitHub [venancio377](https://github.com/venancio377)
- **Escuela:** UTNG · actividad escolar

---

## Contenido

1. [Cómo ejecutar el proyecto](#1-cómo-ejecutar-el-proyecto)
2. [Configurar las llaves de Supabase](#2-configurar-las-llaves-de-supabase)
3. [Flujo de pantallas](#3-flujo-de-pantallas)
4. [Reglas de dinero](#4-reglas-de-dinero)
5. [Base de datos: diagrama de tablas](#5-base-de-datos-diagrama-de-tablas)
6. [Seguridad](#6-seguridad)
7. [Estructura del código](#7-estructura-del-código)
8. [Pruebas (ronda por ronda)](#8-pruebas-ronda-por-ronda)
9. [Prueba manual de RLS con dos usuarios](#9-prueba-manual-de-rls-con-dos-usuarios)
10. [Limitaciones](#10-limitaciones)

---

## 1. Cómo ejecutar el proyecto

Requisitos: Flutter 3.x (probado con Flutter 3.47.2 / Dart 3.13.2) y un proyecto de Supabase.

```powershell
flutter pub get
# 1) Crea env.json con tus llaves (ver sección 2)
# 2) Pega supabase/schema.sql en Supabase > SQL Editor y pulsa Run
flutter run --dart-define-from-file=env.json
```

Pruebas y análisis (no necesitan internet ni llaves):

```powershell
flutter analyze
flutter test
```

### Android

1. Instala [Android Studio](https://developer.android.com/studio) y, desde el SDK Manager, el Android SDK, Platform-Tools y un emulador (o conecta un teléfono).
2. En el teléfono activa **Opciones de desarrollador** y **Depuración USB**.
3. `flutter devices` y luego `flutter run -d <id> --dart-define-from-file=env.json`.

### iPhone

Se necesita macOS con Xcode. Abre `ios/Runner.xcworkspace`, configura el equipo de firma y ejecuta
`flutter run -d <id-del-iphone> --dart-define-from-file=env.json`.

### Web

`flutter run -d chrome --dart-define-from-file=env.json`

---

## 2. Configurar las llaves de Supabase

1. En [supabase.com](https://supabase.com) abre tu proyecto → **Project Settings → API Keys**.
2. Copia la **Project URL** y la llave **publishable** (`sb_publishable_...`) o la **anon public** (`eyJ...`).
3. Copia `env.example.json` como `env.json` en la raíz y pega tus valores:

   ```json
   {
     "SUPABASE_URL": "https://TU-PROYECTO.supabase.co",
     "SUPABASE_ANON_KEY": "sb_publishable_..."
   }
   ```

4. Ejecuta con `--dart-define-from-file=env.json`.

> **`env.json` está en `.gitignore` y nunca se sube al repositorio.**
> **Nunca uses la `service_role` (ni la `sb_secret_...`) en la app.** Esa llave se salta RLS.
> Si por error se configura una llave secreta, o una que no tenga formato de llave pública, la app no arranca y muestra un aviso.

En VS Code puedes agregarlo a `.vscode/launch.json`:

```json
{ "configurations": [ { "name": "gasta_bien", "request": "launch", "type": "dart",
  "args": ["--dart-define-from-file=env.json"] } ] }
```

### Ajustes recomendados en el panel de Supabase

- **Authentication → URL Configuration → Site URL**: a dónde lleva el enlace de “recuperar contraseña”.
- **Authentication → Sign In / Providers → Email → Confirm email**: si está activo, al registrarse la app pide confirmar el correo antes de entrar. Para hacer pruebas rápidas se puede desactivar.

---

## 3. Flujo de pantallas

```
Splash ─┬─ sin sesión ──► Bienvenida ─┬─ Comenzar ──► Registro ─┬─► Configuración inicial ──► Inicio
        │                             │                        └─ (si pide confirmar correo) ─► Inicio de sesión
        │                             └─ Ya tengo cuenta ──► Inicio de sesión ──► Inicio (o Configuración)
        │                                                     └─ ¿Olvidaste tu contraseña? ──► Recuperar acceso
        └─ con sesión válida de Supabase ──► Inicio (o Configuración si la semana no tiene presupuesto)
```

**Barra inferior:** Inicio · Historial · Ahorro · Perfil

| Pantalla | Qué hace |
|---|---|
| Inicio | Saldo disponible, barra de avance, días restantes, actividades por hacer, gasto por categoría y **accesos** a Gastos, Actividades, Categorías, Gastos fijos y Gastos hormiga. También abre Presupuesto semanal y Cerrar semana. |
| Historial | Semanas cerradas (solo consulta) y comparación con la semana anterior. |
| Ahorro | Meta por monto, por porcentaje o ambos; progreso; aportaciones y retiros. |
| Perfil | Datos de la cuenta, lista de control, recordatorios, exportar datos, eliminar cuenta y cerrar sesión. |
| Presupuesto semanal | Dinero de la semana, fechas, gastos fijos que aplican, dinero libre y los mismos **accesos** que Inicio. |
| Configuración inicial | Presupuesto, fechas de la semana, acceso a gastos fijos, **dinero libre calculado** y meta (monto, porcentaje o ambos). |
| Categorías | Crear, editar, desactivar (con opción de **reasignar** los gastos de la semana a otra categoría) y ver todos sus gastos, **incluidas las semanas cerradas**. |
| Detalle / editar actividad | Si la actividad ya está realizada y el cambio afecta el gasto real (monto real, categoría o marca de hormiga), **pide confirmación**. |

---

## 4. Reglas de dinero

- Los importes se guardan en **centavos enteros** (`int` en Dart, `bigint` en SQL). Nunca `double` ni `numeric` para dinero.
- Dinero libre = presupuesto semanal − gastos fijos que tocan esa semana.
- Se puede gastar = dinero libre − ahorro reservado (si la meta tiene porcentaje).
- Saldo disponible = se puede gastar − gasto real (gastos sueltos + actividades realizadas con su monto real).
- Un gasto es hormiga si se marca a mano, si su categoría lo es por defecto o si su monto no pasa del umbral.
- Al cerrar una semana se guarda su resumen (`resumen jsonb`) y empieza la siguiente. **Las semanas cerradas son de solo consulta**: la base de datos rechaza cambios a sus gastos y actividades.

---

## 5. Base de datos: diagrama de tablas

El script completo está en [`supabase/schema.sql`](supabase/schema.sql). Todas las tablas usan `id uuid default gen_random_uuid()`.

```mermaid
erDiagram
    AUTH_USERS ||--|| PERFILES : "id"
    AUTH_USERS ||--o{ CATEGORIAS : "usuario_id"
    AUTH_USERS ||--o{ GASTOS_FIJOS : "usuario_id"
    AUTH_USERS ||--o{ PRESUPUESTOS_SEMANALES : "usuario_id"
    AUTH_USERS ||--o{ METAS_AHORRO : "usuario_id"
    AUTH_USERS ||--o{ RECORDATORIOS : "usuario_id"
    AUTH_USERS ||--o{ LISTA_CONTROL : "usuario_id"
    PRESUPUESTOS_SEMANALES ||--o{ ACTIVIDADES : "presupuesto_id"
    PRESUPUESTOS_SEMANALES ||--o{ GASTOS : "presupuesto_id"
    CATEGORIAS ||--o{ ACTIVIDADES : "categoria_id (sin cascade)"
    CATEGORIAS ||--o{ GASTOS : "categoria_id (sin cascade)"
    METAS_AHORRO ||--o{ MOVIMIENTOS_AHORRO : "meta_id"

    PERFILES {
        uuid id PK "= auth.users.id"
        text nombre
        text municipio
        text moneda "default MXN"
        bigint umbral_hormiga_cent "default 0"
        timestamptz fecha_registro
    }
    CATEGORIAS {
        uuid id PK
        uuid usuario_id FK
        text nombre "único por usuario"
        text icono
        text color
        boolean es_hormiga_por_defecto
        boolean activa
    }
    GASTOS_FIJOS {
        uuid id PK
        uuid usuario_id FK
        text nombre
        bigint monto_cent "> 0"
        periodicidad periodicidad "SEMANAL|QUINCENAL|MENSUAL|OTRA"
        smallint dia_cobro
        boolean activo
    }
    PRESUPUESTOS_SEMANALES {
        uuid id PK
        uuid usuario_id FK
        date fecha_inicio
        date fecha_fin ">= fecha_inicio"
        bigint ingreso_cent ">= 0"
        estado_presupuesto estado "BORRADOR|ACTIVO|CERRADO"
        jsonb resumen "se llena al cerrar"
    }
    METAS_AHORRO {
        uuid id PK
        uuid usuario_id FK
        text nombre
        numeric porcentaje_ahorro "0-100 (no es dinero)"
        bigint monto_meta_cent
        date fecha_inicio
        boolean activa
    }
    MOVIMIENTOS_AHORRO {
        uuid id PK
        uuid meta_id FK
        tipo_movimiento tipo "APORTACION|RETIRO"
        bigint monto_cent "> 0"
        timestamptz fecha
        text nota
    }
    ACTIVIDADES {
        uuid id PK
        uuid presupuesto_id FK
        uuid categoria_id FK
        text nombre
        bigint monto_planeado_cent "> 0"
        date dia
        estado_actividad estado "PENDIENTE|REALIZADA|OMITIDA"
        bigint monto_real_cent
        timestamptz fecha_realizada
        boolean es_hormiga
    }
    GASTOS {
        uuid id PK
        uuid presupuesto_id FK
        uuid categoria_id FK
        text concepto
        bigint monto_cent "> 0"
        timestamptz fecha
        boolean es_hormiga
    }
    RECORDATORIOS {
        uuid id PK
        uuid usuario_id FK
        tipo_recordatorio tipo "GASTO|PRESUPUESTO|AHORRO"
        boolean activo
        time hora
    }
    LISTA_CONTROL {
        uuid id PK
        uuid usuario_id FK
        text texto
        boolean hecho
    }
```

**Funciones SQL (rpc)**

| Función | Para qué | Permisos |
|---|---|---|
| `cerrar_semana(presupuesto, resumen, nuevo_ingreso)` | Pasa la semana a `CERRADO`, guarda el `resumen` y abre la siguiente **en una sola transacción**. | Del usuario (RLS aplica) |
| `mover_semana(presupuesto, inicio)` | Cambia la fecha de inicio; cada actividad conserva su día de la semana. | Del usuario |
| `reasignar_categoria(origen, destino, presupuesto)` | Pasa gastos y actividades de la semana abierta a otra categoría y desactiva la de origen, todo junto. | Del usuario |
| `eliminar_mi_cuenta()` | Borra al usuario de Auth y, en cascada, todos sus datos. | `security definer`, solo afecta a `auth.uid()` |
| `crear_perfil_nuevo_usuario()` (trigger) | Al registrarse crea la fila en `perfiles` con nombre y municipio. | `security definer` |

**Triggers de solo consulta:** `gastos` y `actividades` no se pueden insertar, cambiar ni borrar si su presupuesto está `CERRADO`, y un presupuesto `CERRADO` no se modifica. La única excepción es el borrado en cascada al eliminar la cuenta completa.

---

## 6. Seguridad

- **Contraseñas:** las maneja Supabase Auth. La app nunca las guarda (se quitó el hash local).
- **RLS activado en todas las tablas.** Cada usuario solo ve y modifica lo suyo (`auth.uid()`).
  En `actividades`, `gastos` y `movimientos_ahorro` la política se resuelve por la tabla padre, y además la categoría usada debe ser del mismo usuario.
- **Llaves:** la app solo lleva la llave pública (anon / publishable), que va por `--dart-define-from-file=env.json`. Esa llave es pública por diseño: lo que protege los datos es RLS.
- **Eliminar cuenta:** borrar una fila de `auth.users` requiere privilegios que la llave pública no tiene. En vez de poner la `service_role` en la app (eso sería inseguro), se usa la función `eliminar_mi_cuenta()`. Es `security definer`, vive dentro de la base y solo borra al usuario que la llama (`auth.uid()`). Las demás tablas se borran en cascada.
- **Exportar:** lee de Supabase todas las tablas del usuario (RLS limita a lo suyo) y las muestra como JSON para copiar.

---

## 7. Estructura del código

```
lib/
├── main.dart              Arranque: revisa las llaves e inicializa Supabase
├── theme.dart             Paleta, degradado y formato de pesos
├── models.dart            Modelos (ids uuid, dinero en centavos) y códigos de los enums
├── app_state.dart         Estado global (AppState, ChangeNotifier): cálculos y guardado
├── data/
│   ├── base_datos.dart          Interfaz de acceso (auth + tablas + rpc) y ErrorDatos
│   ├── supabase_base_datos.dart Implementación con supabase_flutter y mensajes en español
│   ├── repositorio.dart         Capa repositorio: filas ⇄ modelos
│   └── cache_local.dart         Copia local para consultar sin conexión
├── widgets/
│   ├── comunes.dart       Campos, botones, tarjetas y confirmaciones
│   └── accesos.dart       Accesos a Gastos, Actividades, Categorías, Fijos y Hormiga
└── screens/               Splash, Bienvenida, Registro, Inicio de sesión, Recuperar acceso,
                           Configuración, Inicio, Historial, Ahorro, Perfil, Presupuesto,
                           Gastos, Actividades, Categorías, Gastos fijos, Gastos hormiga,
                           Cerrar semana y Lista de control
supabase/schema.sql        Tablas, RLS, triggers y funciones
test/
├── widget_test.dart       Splash y reglas de dinero (las 9 pruebas originales)
├── fase3_test.dart        Rondas 1 a 5 (pendientes del documento)
├── repositorio_test.dart  Capa repositorio, errores de red, caché, cuentas y llaves
└── fakes/                 Base de datos falsa en memoria (sin internet)
```

**Cómo se guarda un cambio:** cada método de `AppState` llama primero a Supabase. Solo si responde bien aplica el cambio en memoria y avisa a las pantallas. Si falla (por ejemplo, sin internet), el estado queda igual que antes y se muestra un mensaje en español. Las operaciones de varios pasos (cerrar semana, reasignar categoría, mover semana) son funciones SQL, así que se aplican completas o no se aplican.

---

## 8. Pruebas (ronda por ronda)

Cada ronda muestra primero la prueba que **falla (🔴 rojo)** y luego, tras el cambio, cuando **pasa (🟢 verde)**.
Todas las salidas son reales, copiadas de `flutter test`. Solo se recortaron las líneas de la pila de llamadas (`#4 main.<anonymous closure>…`) y la ruta absoluta del proyecto.

### Ronda 0 · Línea base (Fase 1)

Antes de cambiar nada, `flutter analyze` (incluía la copia duplicada `Gasta-Bien/`) terminó con:

```
48 issues found. (ran in 12.9s)
```

Eran solo avisos `info` (`withOpacity`, `value` y `activeColor` obsoletos y `const` faltantes); no había errores ni warnings. El primer `flutter test` no arrancó por un bloqueo de OneDrive:

```
Flutter failed to delete a directory at "build\unit_test_assets". The flutter tool cannot access the file or directory.
```

Al reintentar, las 9 pruebas originales pasaron:

```
00:03 +9: All tests passed!
```

Se corrigieron los avisos y se quitaron las copias duplicadas. `flutter analyze` quedó en `No issues found!`.

### Ronda 1 · Configuración inicial: dinero libre, fechas, gastos fijos y meta flexible

Prueba: `test/fase3_test.dart` → grupo `ronda 1`.

🔴 **Rojo**

```
00:00 +0: ronda 1: configuración inicial muestra el dinero libre, las fechas y los gastos fijos
══╡ EXCEPTION CAUGHT BY FLUTTER FRAMEWORK ╞═════════════════════════════════════════════════════════
The following assertion was thrown:
ListTile background color or ink splashes may be invisible.
The ListTile is wrapped in a DecoratedBox that has a background color. ...
══╡ EXCEPTION CAUGHT BY FLUTTER TEST FRAMEWORK ╞════════════════════════════════════════════════════
The following TestFailure was thrown running a test:
Expected: exactly one matching candidate
  Actual: _TextWidgetFinder:<Found 0 widgets with text "Dinero libre: $800.00": []>
   Which: means none were found but one was expected
...
00:07 +0 -1: ronda 1: configuración inicial muestra el dinero libre, las fechas y los gastos fijos [E]
```

La prueba destapó además un error real que ya existía: un `ListTile` sobre un fondo de color lanza una aserción de Flutter.

**Cambio:** se rehízo `setup_screen.dart`:
- Muestra la semana con botón *Cambiar*, el total de gastos fijos con *Ver gastos fijos* y el *Dinero libre* en vivo.
- La meta se elige con un selector *Monto / Porcentaje / Ambos*, y con porcentaje muestra cuánto se reserva por semana.
- Se agregó `AppState.configurarSemana`.

En corridas intermedias aparecieron otros dos errores reales, que también se corrigieron:
- `Tarjeta` tenía el mismo problema del `ListTile`; ahora pinta el fondo con `Material`.
- Los botones flotantes compartían `heroTag` (`There are multiple heroes that share the same tag within a subtree.`); ahora usan `heroTag: null`.

En la prueba solo se agregó `ensureVisible` para hacer scroll en la pantalla de prueba de 800×600.

🟢 **Verde**

```
00:00 +0: ronda 1: configuración inicial muestra el dinero libre, las fechas y los gastos fijos
00:03 +1: ronda 1: configuración inicial la meta acepta monto, porcentaje o ambos
00:06 +2: All tests passed!
```

### Ronda 2 · Bienvenida explica para qué sirve la app

🔴 **Rojo**

```
00:00 +0: ronda 2: bienvenida explica para qué sirve la app
The following TestFailure was thrown running a test:
Expected: exactly one matching candidate
  Actual: _TextWidgetFinder:<Found 0 widgets with text "Te ayuda a planear y revisar tus gastos de
cada semana.": []>
   Which: means none were found but one was expected
00:02 +0 -1: ronda 2: bienvenida explica para qué sirve la app [E]
00:02 +0 -1: Some tests failed.
```

**Cambio:** se agregó la frase en `welcome_screen.dart`.

🟢 **Verde**

```
00:00 +0: ronda 2: bienvenida explica para qué sirve la app
00:02 +1: All tests passed!
```

### Ronda 3 · Editar una actividad ya realizada pide confirmación

🔴 **Rojo**

```
test/fase3_test.dart:81:16: Error: The method 'cambioAfectaGastoReal' isn't defined for the type 'AppState'.
...
test/fase3_test.dart:107:63: Error: No named parameter with the name 'realCent'.
      s.editarActividad(a.id, 'Cine', 5, 9000, comida, false, realCent: 12000);
                                                              ^^^^^^^^
00:00 +0 -1: loading test/fase3_test.dart [E]
```

**Cambio:**
- `AppState.cambioAfectaGastoReal` detecta si la actividad está realizada y cambia el monto real, la categoría o la marca de hormiga.
- `editarActividad` acepta `realCent`.
- El formulario muestra *Monto real* y pide confirmación antes de guardar.

🟢 **Verde**

```
00:00 +0: ronda 3: editar actividad realizada detecta cuando el cambio afecta el gasto real
00:00 +1: ronda 3: editar actividad realizada al editar se puede corregir el monto real
00:00 +2: All tests passed!
```

### Ronda 4 · Navegación: Inicio, Historial, Ahorro y Perfil

🔴 **Rojo**

```
test/fase3_test.dart:10:8: Error: Error when reading 'lib/widgets/accesos.dart': El sistema no puede encontrar el archivo especificado
import 'package:gasta_bien/widgets/accesos.dart';
       ^
test/fase3_test.dart:143:32: Error: Undefined name 'AccesosSemana'.
      final zona = find.byType(AccesosSemana);
                               ^^^^^^^^^^^^^
00:00 +0 -1: loading test/fase3_test.dart [E]
00:00 +0 -1: Some tests failed.
```

**Cambio:**
- Nueva barra inferior y nuevo widget `AccesosSemana`, que se usa en Inicio y en Presupuesto semanal.
- Historial y Perfil ahora funcionan como pestañas.
- Se quitó la pestaña *Más*; la lista de control y el cierre de sesión pasaron a Perfil.
- En la prueba solo se indicó cuál `Scrollable` usar, porque la pantalla tiene dos.

🟢 **Verde**

```
00:00 +0: ronda 4: navegación la barra inferior es Inicio, Historial, Ahorro y Perfil
00:04 +1: ronda 4: navegación Inicio tiene accesos a las pantallas de la semana
00:04 +2: ronda 4: navegación Presupuesto semanal tiene los mismos accesos
00:06 +3: All tests passed!
```

### Ronda 5 · Categorías: reasignar antes de desactivar y gastos de semanas cerradas

🔴 **Rojo**

```
test/fase3_test.dart:128:9: Error: The method 'desactivarCategoria' isn't defined for the type 'AppState'.
      s.desactivarCategoria(comida, reasignarA: otro);
        ^^^^^^^^^^^^^^^^^^^
test/fase3_test.dart:146:23: Error: The method 'gastosDeCategoria' isn't defined for the type 'AppState'.
      final lista = s.gastosDeCategoria(transporte);
                      ^^^^^^^^^^^^^^^^^
00:00 +0 -1: loading test/fase3_test.dart [E]
```

**Cambio:**
- `desactivarCategoria(id, reasignarA:)` pasa a otra categoría solo los gastos y actividades de la semana en curso, porque la cerrada es de solo consulta.
- `gastosDeCategoria(id)` incluye las semanas cerradas.
- La pantalla ofrece *Pasar y desactivar*.

🟢 **Verde**

```
00:00 +0: ronda 5: categorías reasigna los gastos de la semana antes de desactivar
00:00 +1: ronda 5: categorías los gastos de una categoría incluyen las semanas cerradas
00:00 +2: All tests passed!
```

### Ronda 6 · Migración a Supabase

Al cambiar `AppState` para que guarde en Supabase (ids `uuid`, métodos asíncronos y sin hash local), las pruebas anteriores dejaron de compilar.

🔴 **Rojo**

```
test/fase3_test.dart:13:22: Error: The method 'eliminarTodo' isn't defined for the type 'AppState'.
  setUp(() => estado.eliminarTodo());
                     ^^^^^^^^^^^^
test/widget_test.dart:52:25: Error: The getter 'passwordHash' isn't defined for the type 'Usuario'.
      expect(s.usuario!.passwordHash.contains('secreta123'), isFalse);
                        ^^^^^^^^^^^^
00:00 +0 -2: Some tests failed.
Failing tests:
  test/fase3_test.dart: loading test/fase3_test.dart
  test/widget_test.dart: loading test/widget_test.dart
```

**Cambio:**
- Se creó la capa `lib/data/` y una base de datos falsa en memoria (`test/fakes/base_datos_fake.dart`) que imita RLS, los triggers y las funciones SQL.
- Las pruebas ahora inician una sesión falsa y usan `await`. **No se borró ninguna prueba ni se cambió ninguna aserción de dinero.**
- La prueba *"la contraseña se guarda como hash"* se reemplazó por *"la contraseña no se guarda en la app y el acceso valida bien"*, porque el hash local se quitó a propósito.

🟢 **Verde**

```
00:12 +16: test/fase3_test.dart: ronda 4: navegación la barra inferior es Inicio, Historial, Ahorro y Perfil
00:13 +17: test/fase3_test.dart: ronda 4: navegación Inicio tiene accesos a las pantallas de la semana
00:14 +18: test/fase3_test.dart: ronda 4: navegación Presupuesto semanal tiene los mismos accesos
00:15 +19: All tests passed!
```

### Ronda 7 · Pruebas del repositorio (sin internet)

`test/repositorio_test.dart` cubre:
- el primer inicio de sesión;
- los centavos enteros en la base;
- recargar la sesión;
- las fechas de las actividades;
- cerrar la semana con su `resumen`;
- el bloqueo de semanas cerradas;
- que una falla de red no deje nada a medias;
- la caché sin conexión;
- que un usuario no vea ni borre datos de otro;
- la confirmación de correo, recuperar acceso, eliminar cuenta y exportar;
- el arranque con sesión;
- los mensajes de error en español.

> Aclaración honesta: estas pruebas se escribieron **después** de implementar la capa de datos, así que no tuvieron fase roja. Pasaron a la primera.

🟢 **Verde**

```
00:00 +17: llaves y mensajes la app rechaza una llave secreta o vacía
00:00 +18: llaves y mensajes los errores de Supabase se muestran en español
00:00 +19: All tests passed!
```

### Ronda 8 · La app avisa si la llave no parece una llave pública

Al revisar `env.json` se vio que la llave configurada no tenía formato de llave de Supabase. Se escribió primero la prueba.

🔴 **Rojo**

```
00:00 +0: llaves y mensajes la app avisa si la llave no parece una llave pública de Supabase
00:00 +0 -1: llaves y mensajes la app avisa si la llave no parece una llave pública de Supabase [E]
  Expected: contains 'no parece'
    Actual: <null>
     Which: is not a string, map or iterable
00:00 +0 -1: Some tests failed.
```

**Cambio:** `revisarLlaves` en `main.dart` solo acepta `sb_publishable_...` o un JWT con `role: anon`.

🟢 **Verde**

```
00:00 +0: llaves y mensajes la app rechaza una llave secreta o vacía
00:00 +1: llaves y mensajes la app avisa si la llave no parece una llave pública de Supabase
00:00 +2: llaves y mensajes los errores de Supabase se muestran en español
00:00 +3: All tests passed!
```

### Resultado final

```
$ flutter analyze
Analyzing gasta_bien...
No issues found! (ran in 11.5s)

$ flutter test
...
00:12 +39: test/fase3_test.dart: ronda 4: navegación Inicio tiene accesos a las pantallas de la semana
00:12 +40: test/fase3_test.dart: ronda 4: navegación Presupuesto semanal tiene los mismos accesos
00:13 +41: All tests passed!
```

Total: **41 pruebas**. Son 9 originales en `widget_test.dart`, 10 en `fase3_test.dart` y 22 en `repositorio_test.dart`.

---

## 9. Prueba manual de RLS con dos usuarios

Las pruebas automáticas usan una base falsa. Esta prueba confirma que **Supabase real** no deja ver datos ajenos.

**Preparación**

1. Ejecuta `supabase/schema.sql` en **SQL Editor** (debe terminar sin errores).
2. Para no depender del correo: **Authentication → Sign In / Providers → Email** y desactiva *Confirm email* durante la prueba.

**En la app**

3. Regístrate como **Usuario A** (`a.prueba@correo.com`).
   - Define un presupuesto de $1000.
   - Registra el gasto **«Gasto secreto de A»** por **$123.45**.
   - Cierra sesión (Perfil → Cerrar sesión).
4. Regístrate como **Usuario B** (`b.prueba@correo.com`) y revisa:
   - En Inicio el gasto total es $0 y no aparece «Gasto secreto de A».
   - Historial está vacío.
   - En Perfil → *Exportar mis datos* no aparece «Gasto secreto de A», ni el correo de A, ni su `usuario_id`.

**En el SQL Editor** (confirma la política en la base)

5. Como `postgres`, obtén los ids:

   ```sql
   select id, email from auth.users where email like '%.prueba@correo.com';
   select id, usuario_id from public.presupuestos_semanales where estado <> 'CERRADO';
   select id, usuario_id from public.categorias where nombre = 'Comida';
   ```

6. Simula ser el Usuario B y trata de leer y escribir datos de A. Reemplaza los `<...>` con los ids del paso 5:

   ```sql
   begin;
   set local role authenticated;
   select set_config('request.jwt.claims',
     json_build_object('sub', '<id de B>', 'role', 'authenticated')::text, true);

   -- Debe devolver 0 filas: B no ve el gasto de A.
   select * from public.gastos where concepto = 'Gasto secreto de A';

   -- Debe devolver solo filas de B.
   select distinct usuario_id from public.presupuestos_semanales;

   -- Debe dar 0 (no actualiza nada de A).
   update public.gastos set monto_cent = 1 where concepto = 'Gasto secreto de A';

   -- Debe FALLAR con: new row violates row-level security policy
   insert into public.gastos (presupuesto_id, categoria_id, concepto, monto_cent)
   values ('<presupuesto de A>', '<categoría Comida de A>', 'Intruso', 100);
   rollback;
   ```

7. Repite el paso 6 con el `sub` del **Usuario A**. El primer `select` ahora sí debe mostrar su gasto.
8. **Semana cerrada:** como Usuario A, cierra la semana en la app. Luego repite el paso 6 con el `sub` de A y ejecuta:

   ```sql
   update public.gastos set monto_cent = 1 where concepto = 'Gasto secreto de A';
   ```

   Debe fallar con `SEMANA_CERRADA: la semana está cerrada y es de solo consulta`.
9. Al terminar, vuelve a activar *Confirm email*. Puedes borrar los usuarios de prueba desde **Authentication → Users**; sus datos se borran en cascada.

Resultado esperado: B nunca ve, cambia ni inserta datos de A, y nadie puede cambiar una semana cerrada.

---

## 10. Limitaciones

- **La app necesita conexión para guardar.** Cada cambio se guarda en Supabase al momento. Sin internet, la app abre la **última copia guardada en el teléfono** (la semana en curso y el historial) en modo **solo consulta**: se puede ver todo, pero no guardar cambios hasta volver a abrirla con conexión.
- Al **cerrar sesión** se borra la copia local por privacidad.
- **Recuperar contraseña:** la app envía el correo (`resetPasswordForEmail`). El enlace abre la *Site URL* configurada en Supabase. Todavía no hay pantalla dentro de la app para escribir la contraseña nueva; requiere configurar *deep links*.
- Los **recordatorios** se guardan como preferencia en Supabase, pero todavía no envían notificaciones al teléfono.
- Las pruebas automáticas usan una base falsa. La seguridad real de RLS se comprueba con la prueba manual de la sección 9.
