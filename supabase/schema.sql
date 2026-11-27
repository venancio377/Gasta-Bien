-- =====================================================================
-- GASTA BIEN · Esquema de base de datos para Supabase (PostgreSQL)
-- Pégalo completo en Supabase > SQL Editor > New query y pulsa Run.
-- Se puede volver a ejecutar: borra y crea de nuevo los objetos de la app
-- (OJO: al reejecutarlo se pierden los datos de las tablas de la app).
--
-- Reglas:
--   * Dinero en centavos enteros (bigint). Nunca numeric ni float.
--   * Las contraseñas las maneja Supabase Auth (auth.users).
--   * RLS en todas las tablas: cada usuario solo ve y cambia lo suyo.
--   * Las semanas CERRADAS son de solo consulta (triggers).
--
-- Todo va en una transacción: si algo falla, no se aplica nada.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 0. Limpieza: permite reejecutar el script.
--    Solo borra objetos de la app en el esquema public. No borra ni
--    altera auth.users ni nada del esquema auth (la única excepción es el
--    trigger propio "al_crear_usuario", ver sección 6).
-- ---------------------------------------------------------------------

-- 0.1 Las 10 tablas (CASCADE quita también sus políticas, índices y
--     triggers de semana cerrada).
drop table if exists public.lista_control cascade;
drop table if exists public.recordatorios cascade;
drop table if exists public.gastos cascade;
drop table if exists public.actividades cascade;
drop table if exists public.movimientos_ahorro cascade;
drop table if exists public.metas_ahorro cascade;
drop table if exists public.presupuestos_semanales cascade;
drop table if exists public.gastos_fijos cascade;
drop table if exists public.categorias cascade;
drop table if exists public.perfiles cascade;

-- 0.2 Funciones y triggers que crea este script.
drop trigger if exists al_crear_usuario on auth.users;
drop function if exists public.crear_perfil_nuevo_usuario() cascade;
drop function if exists public.cerrar_semana(uuid, jsonb, bigint) cascade;
drop function if exists public.mover_semana(uuid, date) cascade;
drop function if exists public.reasignar_categoria(uuid, uuid, uuid) cascade;
drop function if exists public.eliminar_mi_cuenta() cascade;
drop function if exists public.proteger_semana_cerrada() cascade;
drop function if exists public.proteger_presupuesto_cerrado() cascade;
-- Función de una versión anterior del script (ya no se crea).
drop function if exists public.borrando_cuenta() cascade;

-- 0.3 Tipos enumerados.
drop type if exists public.periodicidad cascade;
drop type if exists public.estado_presupuesto cascade;
drop type if exists public.estado_actividad cascade;
drop type if exists public.tipo_movimiento cascade;
drop type if exists public.tipo_recordatorio cascade;

-- ---------------------------------------------------------------------
-- 1. Tipos enumerados
-- ---------------------------------------------------------------------
create type public.periodicidad as enum ('SEMANAL', 'QUINCENAL', 'MENSUAL', 'OTRA');
create type public.estado_presupuesto as enum ('BORRADOR', 'ACTIVO', 'CERRADO');
create type public.estado_actividad as enum ('PENDIENTE', 'REALIZADA', 'OMITIDA');
create type public.tipo_movimiento as enum ('APORTACION', 'RETIRO');
create type public.tipo_recordatorio as enum ('GASTO', 'PRESUPUESTO', 'AHORRO');

-- ---------------------------------------------------------------------
-- 2. Tablas
-- ---------------------------------------------------------------------

-- Perfil: una fila por usuario de Auth. Se crea sola al registrarse.
create table public.perfiles (
  id                   uuid primary key references auth.users (id) on delete cascade,
  nombre               text not null check (char_length(trim(nombre)) between 1 and 80),
  municipio            text not null default 'Otro' check (char_length(municipio) between 1 and 80),
  moneda               text not null default 'MXN' check (moneda ~ '^[A-Z]{3}$'),
  umbral_hormiga_cent  bigint not null default 0 check (umbral_hormiga_cent >= 0),
  fecha_registro       timestamptz not null default now()
);

create table public.categorias (
  id                      uuid primary key default gen_random_uuid(),
  usuario_id              uuid not null default auth.uid() references auth.users (id) on delete cascade,
  nombre                  text not null check (char_length(trim(nombre)) between 1 and 40),
  icono                   text not null default 'category',
  color                   text not null default '#8A94A6' check (color ~ '^#[0-9A-Fa-f]{6}$'),
  es_hormiga_por_defecto  boolean not null default false,
  activa                  boolean not null default true
);
-- Nombre único por usuario (sin distinguir mayúsculas).
create unique index categorias_nombre_unico on public.categorias (usuario_id, lower(nombre));

create table public.gastos_fijos (
  id            uuid primary key default gen_random_uuid(),
  usuario_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  nombre        text not null check (char_length(trim(nombre)) between 1 and 60),
  monto_cent    bigint not null check (monto_cent > 0),
  periodicidad  public.periodicidad not null default 'SEMANAL',
  -- SEMANAL: día de la semana 1-7. QUINCENAL/MENSUAL: día del mes 1-31.
  dia_cobro     smallint not null default 1 check (dia_cobro between 1 and 31),
  activo        boolean not null default true,
  check (periodicidad <> 'SEMANAL' or dia_cobro between 1 and 7)
);
create index gastos_fijos_usuario on public.gastos_fijos (usuario_id);

create table public.presupuestos_semanales (
  id            uuid primary key default gen_random_uuid(),
  usuario_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  fecha_inicio  date not null,
  fecha_fin     date not null,
  ingreso_cent  bigint not null default 0 check (ingreso_cent >= 0),
  estado        public.estado_presupuesto not null default 'BORRADOR',
  -- Totales congelados al cerrar la semana (null mientras está abierta).
  resumen       jsonb,
  check (fecha_fin >= fecha_inicio),
  check (estado <> 'CERRADO' or resumen is not null)
);
create index presupuestos_usuario on public.presupuestos_semanales (usuario_id, fecha_inicio desc);
-- Solo una semana abierta (BORRADOR o ACTIVO) por usuario.
create unique index presupuestos_una_abierta
  on public.presupuestos_semanales (usuario_id) where estado <> 'CERRADO';

create table public.metas_ahorro (
  id                 uuid primary key default gen_random_uuid(),
  usuario_id         uuid not null default auth.uid() references auth.users (id) on delete cascade,
  nombre             text not null check (char_length(trim(nombre)) between 1 and 60),
  -- Es un porcentaje (no es dinero), por eso puede llevar decimales.
  porcentaje_ahorro  numeric(5, 2) check (porcentaje_ahorro > 0 and porcentaje_ahorro <= 100),
  monto_meta_cent    bigint check (monto_meta_cent > 0),
  fecha_inicio       date not null default current_date,
  activa             boolean not null default true,
  -- La meta se define por monto, por porcentaje o por ambos.
  check (monto_meta_cent is not null or porcentaje_ahorro is not null)
);
create index metas_usuario on public.metas_ahorro (usuario_id);

create table public.movimientos_ahorro (
  id          uuid primary key default gen_random_uuid(),
  meta_id     uuid not null references public.metas_ahorro (id) on delete cascade,
  tipo        public.tipo_movimiento not null,
  monto_cent  bigint not null check (monto_cent > 0),
  fecha       timestamptz not null default now(),
  nota        text not null default '' check (char_length(nota) <= 200)
);
create index movimientos_meta on public.movimientos_ahorro (meta_id);

create table public.actividades (
  id                   uuid primary key default gen_random_uuid(),
  presupuesto_id       uuid not null references public.presupuestos_semanales (id) on delete cascade,
  -- Sin ON DELETE CASCADE: una categoría con historial no se puede borrar.
  categoria_id         uuid not null references public.categorias (id),
  nombre               text not null check (char_length(trim(nombre)) between 1 and 80),
  monto_planeado_cent  bigint not null check (monto_planeado_cent > 0),
  dia                  date not null,
  estado               public.estado_actividad not null default 'PENDIENTE',
  monto_real_cent      bigint check (monto_real_cent > 0),
  fecha_realizada      timestamptz,
  es_hormiga           boolean not null default false,
  -- El monto real solo existe si la actividad está realizada.
  check ((estado = 'REALIZADA') = (monto_real_cent is not null))
);
create index actividades_presupuesto on public.actividades (presupuesto_id);
create index actividades_categoria on public.actividades (categoria_id);

create table public.gastos (
  id              uuid primary key default gen_random_uuid(),
  presupuesto_id  uuid not null references public.presupuestos_semanales (id) on delete cascade,
  -- Sin ON DELETE CASCADE: protege el historial.
  categoria_id    uuid not null references public.categorias (id),
  concepto        text not null check (char_length(trim(concepto)) between 1 and 80),
  monto_cent      bigint not null check (monto_cent > 0),
  fecha           timestamptz not null default now(),
  es_hormiga      boolean not null default false
);
create index gastos_presupuesto on public.gastos (presupuesto_id);
create index gastos_categoria on public.gastos (categoria_id);

create table public.recordatorios (
  id          uuid primary key default gen_random_uuid(),
  usuario_id  uuid not null default auth.uid() references auth.users (id) on delete cascade,
  tipo        public.tipo_recordatorio not null,
  activo      boolean not null default false,
  hora        time not null default '20:00',
  unique (usuario_id, tipo)
);

create table public.lista_control (
  id          uuid primary key default gen_random_uuid(),
  usuario_id  uuid not null default auth.uid() references auth.users (id) on delete cascade,
  texto       text not null check (char_length(trim(texto)) between 1 and 120),
  hecho       boolean not null default false
);
create index lista_usuario on public.lista_control (usuario_id);

-- ---------------------------------------------------------------------
-- 3. Seguridad por filas (RLS): cada usuario solo ve y cambia lo suyo
-- ---------------------------------------------------------------------
alter table public.perfiles               enable row level security;
alter table public.categorias             enable row level security;
alter table public.gastos_fijos           enable row level security;
alter table public.presupuestos_semanales enable row level security;
alter table public.metas_ahorro           enable row level security;
alter table public.movimientos_ahorro     enable row level security;
alter table public.actividades            enable row level security;
alter table public.gastos                 enable row level security;
alter table public.recordatorios          enable row level security;
alter table public.lista_control          enable row level security;

-- Perfil: el id es el del usuario.
create policy perfiles_propios on public.perfiles
  for all to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Tablas con usuario_id directo.
create policy categorias_propias on public.categorias
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

create policy fijos_propios on public.gastos_fijos
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

create policy presupuestos_propios on public.presupuestos_semanales
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

create policy metas_propias on public.metas_ahorro
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

create policy recordatorios_propios on public.recordatorios
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

create policy lista_propia on public.lista_control
  for all to authenticated
  using (usuario_id = (select auth.uid()))
  with check (usuario_id = (select auth.uid()));

-- Tablas hijas: el permiso se resuelve por la tabla padre.
-- Además, la categoría usada también debe ser del mismo usuario.
create policy actividades_por_presupuesto on public.actividades
  for all to authenticated
  using (exists (
    select 1 from public.presupuestos_semanales p
    where p.id = presupuesto_id and p.usuario_id = (select auth.uid())))
  with check (
    exists (
      select 1 from public.presupuestos_semanales p
      where p.id = presupuesto_id and p.usuario_id = (select auth.uid()))
    and exists (
      select 1 from public.categorias c
      where c.id = categoria_id and c.usuario_id = (select auth.uid())));

create policy gastos_por_presupuesto on public.gastos
  for all to authenticated
  using (exists (
    select 1 from public.presupuestos_semanales p
    where p.id = presupuesto_id and p.usuario_id = (select auth.uid())))
  with check (
    exists (
      select 1 from public.presupuestos_semanales p
      where p.id = presupuesto_id and p.usuario_id = (select auth.uid()))
    and exists (
      select 1 from public.categorias c
      where c.id = categoria_id and c.usuario_id = (select auth.uid())));

create policy movimientos_por_meta on public.movimientos_ahorro
  for all to authenticated
  using (exists (
    select 1 from public.metas_ahorro m
    where m.id = meta_id and m.usuario_id = (select auth.uid())))
  with check (exists (
    select 1 from public.metas_ahorro m
    where m.id = meta_id and m.usuario_id = (select auth.uid())));

-- ---------------------------------------------------------------------
-- 4. Semanas cerradas = solo consulta
-- ---------------------------------------------------------------------

-- Excepción: los borrados EN CASCADA (pg_trigger_depth() > 1) sí pasan.
-- Solo ocurren al borrar la cuenta completa (desde la app con
-- eliminar_mi_cuenta o desde el panel de Supabase). Un usuario que intente
-- borrar directamente una semana cerrada o sus gastos sigue bloqueado.

-- Gastos y actividades: no se crean, cambian ni borran en una semana CERRADA.
create function public.proteger_semana_cerrada()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_estado public.estado_presupuesto;
begin
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then
    return old;
  end if;

  if tg_op in ('UPDATE', 'DELETE') then
    select estado into v_estado
      from public.presupuestos_semanales where id = old.presupuesto_id;
    if v_estado = 'CERRADO' then
      raise exception 'SEMANA_CERRADA: la semana está cerrada y es de solo consulta'
        using errcode = 'P0001';
    end if;
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    select estado into v_estado
      from public.presupuestos_semanales where id = new.presupuesto_id;
    if v_estado = 'CERRADO' then
      raise exception 'SEMANA_CERRADA: la semana está cerrada y es de solo consulta'
        using errcode = 'P0001';
    end if;
  end if;

  return coalesce(new, old);
end;
$$;

create trigger actividades_semana_cerrada
  before insert or update or delete on public.actividades
  for each row execute function public.proteger_semana_cerrada();

create trigger gastos_semana_cerrada
  before insert or update or delete on public.gastos
  for each row execute function public.proteger_semana_cerrada();

-- El presupuesto cerrado tampoco se modifica ni se borra.
create function public.proteger_presupuesto_cerrado()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE' and pg_trigger_depth() > 1 then
    return old;
  end if;
  if old.estado = 'CERRADO' then
    raise exception 'SEMANA_CERRADA: la semana está cerrada y es de solo consulta'
      using errcode = 'P0001';
  end if;
  return coalesce(new, old);
end;
$$;

create trigger presupuesto_cerrado
  before update or delete on public.presupuestos_semanales
  for each row execute function public.proteger_presupuesto_cerrado();

-- ---------------------------------------------------------------------
-- 5. Funciones de la app (rpc). Todas corren con los permisos del
--    usuario (security invoker), así que RLS sigue aplicando.
-- ---------------------------------------------------------------------

-- Cerrar semana en UNA sola operación: guarda el resumen, pasa la semana
-- a CERRADO y abre la siguiente. Devuelve el id de la nueva semana.
create function public.cerrar_semana(
  p_presupuesto_id      uuid,
  p_resumen             jsonb,
  p_nuevo_ingreso_cent  bigint
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_fin    date;
  v_nuevo  uuid;
begin
  if p_nuevo_ingreso_cent is null or p_nuevo_ingreso_cent < 0 then
    raise exception 'El ingreso de la nueva semana no es válido' using errcode = '22023';
  end if;

  update public.presupuestos_semanales
     set estado = 'CERRADO', resumen = p_resumen
   where id = p_presupuesto_id
     and usuario_id = (select auth.uid())
     and estado <> 'CERRADO'
  returning fecha_fin into v_fin;

  if v_fin is null then
    raise exception 'No se encontró una semana abierta para cerrar' using errcode = 'P0002';
  end if;

  insert into public.presupuestos_semanales (usuario_id, fecha_inicio, fecha_fin, ingreso_cent, estado)
  values ((select auth.uid()), v_fin + 1, v_fin + 7, p_nuevo_ingreso_cent,
          case when p_nuevo_ingreso_cent > 0 then 'ACTIVO'::public.estado_presupuesto
               else 'BORRADOR'::public.estado_presupuesto end)
  returning id into v_nuevo;

  return v_nuevo;
end;
$$;

-- Cambiar el primer día de la semana abierta. Cada actividad conserva su
-- día de la semana (lunes, martes...) dentro del nuevo rango de fechas.
create function public.mover_semana(p_presupuesto_id uuid, p_inicio date)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_inicio date;
begin
  select fecha_inicio into v_inicio
    from public.presupuestos_semanales
   where id = p_presupuesto_id
     and usuario_id = (select auth.uid())
     and estado <> 'CERRADO';
  if v_inicio is null then
    raise exception 'No se encontró una semana abierta' using errcode = 'P0002';
  end if;

  update public.actividades
     set dia = p_inicio + ((extract(isodow from dia)::int
                            - extract(isodow from p_inicio)::int + 7) % 7)
   where presupuesto_id = p_presupuesto_id;

  update public.presupuestos_semanales
     set fecha_inicio = p_inicio, fecha_fin = p_inicio + 6
   where id = p_presupuesto_id;
end;
$$;

-- Pasar los gastos y actividades de la semana abierta de una categoría a
-- otra y desactivar la de origen, todo junto. Las semanas cerradas no se
-- tocan. Devuelve cuántas filas se movieron.
create function public.reasignar_categoria(
  p_origen          uuid,
  p_destino         uuid,
  p_presupuesto_id  uuid
)
returns integer
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_gastos       integer := 0;
  v_actividades  integer := 0;
begin
  if p_destino is not null then
    if p_destino = p_origen then
      raise exception 'Elige una categoría distinta' using errcode = '22023';
    end if;

    update public.gastos set categoria_id = p_destino
     where categoria_id = p_origen and presupuesto_id = p_presupuesto_id;
    get diagnostics v_gastos = row_count;

    update public.actividades set categoria_id = p_destino
     where categoria_id = p_origen and presupuesto_id = p_presupuesto_id;
    get diagnostics v_actividades = row_count;
  end if;

  update public.categorias set activa = false
   where id = p_origen and usuario_id = (select auth.uid());
  if not found then
    raise exception 'No se encontró la categoría' using errcode = 'P0002';
  end if;

  return v_gastos + v_actividades;
end;
$$;

-- ---------------------------------------------------------------------
-- 6. Funciones con privilegios (security definer). No usan la
--    service_role: corren dentro de la base y solo tocan al usuario
--    que las llama (auth.uid()).
-- ---------------------------------------------------------------------

-- Al registrarse en Auth se crea su fila en perfiles con el nombre y el
-- municipio que la app manda como metadatos del registro.
create function public.crear_perfil_nuevo_usuario()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.perfiles (id, nombre, municipio)
  values (
    new.id,
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'nombre'), ''), 'Estudiante'), 80),
    left(coalesce(nullif(trim(new.raw_user_meta_data ->> 'municipio'), ''), 'Otro'), 80)
  );
  return new;
end;
$$;

create trigger al_crear_usuario
  after insert on auth.users
  for each row execute function public.crear_perfil_nuevo_usuario();

-- Eliminar mi cuenta: borra al usuario de Auth y, en cascada, todos sus
-- datos (perfil, categorías, semanas, gastos, ahorro, etc.).
create function public.eliminar_mi_cuenta()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Necesitas iniciar sesión' using errcode = '42501';
  end if;
  -- El borrado sigue en cascada por todas las tablas de la app.
  delete from auth.users where id = v_uid;
end;
$$;

-- Permisos de ejecución: solo usuarios con sesión.
revoke all on function public.cerrar_semana(uuid, jsonb, bigint) from public, anon;
revoke all on function public.mover_semana(uuid, date) from public, anon;
revoke all on function public.reasignar_categoria(uuid, uuid, uuid) from public, anon;
revoke all on function public.eliminar_mi_cuenta() from public, anon;
revoke all on function public.crear_perfil_nuevo_usuario() from public, anon, authenticated;
grant execute on function public.cerrar_semana(uuid, jsonb, bigint) to authenticated;
grant execute on function public.mover_semana(uuid, date) to authenticated;
grant execute on function public.reasignar_categoria(uuid, uuid, uuid) to authenticated;
grant execute on function public.eliminar_mi_cuenta() to authenticated;

-- ---------------------------------------------------------------------
-- 7. Permisos de tablas. RLS decide QUÉ filas; esto decide si el rol
--    puede usar la tabla. Usuarios con sesión: sí. Sin sesión: no.
-- ---------------------------------------------------------------------
grant usage on schema public to authenticated;
grant select, insert, update, delete on all tables in schema public to authenticated;
revoke all on all tables in schema public from anon;

commit;
