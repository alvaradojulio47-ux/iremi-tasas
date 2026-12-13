-- ===== APP IREMI · ETAPA 23: tres tramos de tasa para Venezuela =====
--
-- Qué cambia:
--   Hoy hay dos tasas de bolívares: la normal y la "preferencial" desde $200.000.
--   Pasan a ser tres:
--
--       Tasa normal             desde $10.000     ej. 976
--       Tasa plus               desde $150.000    ej. 977   (+1 punto)
--       Tasa preferencial plus  desde $250.000    ej. 978   (+2 puntos)
--
--   Un "punto" es 1 bolívar por cada CLP 1.000.
--
-- Esta etapa hace tres cosas:
--   1. Agrega la columna que guarda la tercera tasa.
--   2. Deja los montos y el salto en robot_config, para que los cambies desde
--      la app (Más → Robot) sin pedirle nada a nadie.
--   3. Crea la vista de control: las ventas grandes que NO recibieron la tasa
--      que les tocaba.
--
--   El control existe porque la tasa se da en Binance, no en la app. Nada
--   aplica los tramos solo: son una lista de precios que hay que honrar a mano.
--   Esta vista avisa cuando no se honró.
--
-- No toca ninguna venta ni tasa anterior. Se puede correr más de una vez.

-- ---------------------------------------------------------------------------
-- 1. La tercera tasa
-- ---------------------------------------------------------------------------
alter table tasas_diarias add column if not exists ves_pref2 numeric;

comment on column tasas_diarias.ves_pref2 is
  'Tasa preferencial plus de bolívares (tramo desde $250.000). Bs por 1 CLP.';

-- ---------------------------------------------------------------------------
-- 2. Los tramos, configurables desde la app
-- ---------------------------------------------------------------------------
insert into robot_config (clave, valor, descripcion) values
  ('tramo_plus_desde',  '150000',
   'Tasa plus: monto en CLP desde el cual el cliente recibe 1 punto más'),
  ('tramo_pref_desde',  '250000',
   'Tasa preferencial plus: monto en CLP desde el cual recibe 2 puntos más'),
  ('tramo_salto',       '1',
   'Cuántos puntos sube cada tramo (1 punto = 1 Bs por cada CLP 1.000)')
on conflict (clave) do nothing;

-- ---------------------------------------------------------------------------
-- 2b. Margen por moneda
-- ---------------------------------------------------------------------------
--   Hasta hoy el margen era UN solo número para todas las monedas: el mismo 6%
--   para Venezuela, Colombia, Perú y el euro. Eso impedía, por ejemplo, subir
--   solo el euro.
--
--   Ahora cada moneda puede tener el suyo. La que no tenga uno propio sigue
--   usando el margen general que escribes en la pantalla de tasas.
--
--   El euro arranca en 11% por una razón concreta: su libro P2P tiene 4,23% de
--   dispersión entre el mejor aviso y el centro, y la app venía fijando contra
--   el mejor. Al medirlo contra el centro, el margen real del euro era 2,6%
--   y no el 6,5% que mostraba. En noviembre dejó 0,33%.
--
--   Para cambiar cualquiera: app → Más → Robot.
--   Para que una moneda vuelva al margen general, borra su valor.

insert into robot_config (clave, valor, descripcion) values
  ('margen_eur', '11',
   'Margen propio del euro, en %. Su libro P2P es el más disperso de todos.')
on conflict (clave) do nothing;

-- Las demás quedan comentadas: existen como ejemplo de qué escribir el día que
-- quieras separar otra moneda. Descoméntalas solo si vas a usarlas.
--
-- insert into robot_config (clave, valor, descripcion) values
--   ('margen_cop', '3',   'Margen propio de Colombia, en %'),
--   ('margen_pen', '3',   'Margen propio de Perú, en %'),
--   ('margen_ves', '6',   'Margen propio de Venezuela, en %')
-- on conflict (clave) do nothing;

-- ---------------------------------------------------------------------------
-- 3. El control: ventas que no recibieron su tramo
-- ---------------------------------------------------------------------------
create or replace view v_tramo_no_aplicado
with (security_invoker = true) as
with cfg as (
  select max(valor::numeric) filter (where clave = 'tramo_plus_desde') as plus_desde,
         max(valor::numeric) filter (where clave = 'tramo_pref_desde') as pref_desde
    from robot_config
),
ventas as (
  select o.order_number,
         (o.creado at time zone 'America/Santiago')::date as dia,
         o.creado,
         o.cuenta,
         coalesce(o.contraparte, '')      as cliente,
         o.monto_fiat,
         o.clp_final,
         o.monto_fiat / nullif(o.clp_final, 0) as tasa_recibida
    from v_ordenes o
   where o.tipo   = 'SELL'
     and o.estado = 'COMPLETED'
     and o.fiat   = 'VES'
     and coalesce(o.revision, '') not in ('gasto', 'transf_local')
     and o.clp_final > 0
     and o.monto_fiat > 0
)
select v.dia,
       v.cliente,
       v.clp_final                                    as pago_clp,
       round(v.monto_fiat)                            as recibio_bs,
       case when v.clp_final >= c.pref_desde then 'preferencial plus'
            else 'plus' end                           as tramo_que_le_tocaba,
       round(1000 * v.tasa_recibida, 1)               as tasa_recibida,
       round(1000 * t.deberia, 1)                     as tasa_que_le_tocaba,
       round(v.clp_final * (t.deberia - v.tasa_recibida)) as bs_que_faltaron,
       v.cuenta,
       v.order_number
  from ventas v
  cross join cfg c
  cross join lateral (
    select case when v.clp_final >= c.pref_desde
                then coalesce(td.ves_pref2, td.ves_pref, td.ves)
                else coalesce(td.ves_pref, td.ves) end as deberia
      from tasas_diarias td
     where td.fecha = v.dia
  ) t
 where v.clp_final >= c.plus_desde
   and t.deberia is not null
   -- media décima de tolerancia, para no marcar diferencias de redondeo
   and v.tasa_recibida < t.deberia - 0.0005
 order by v.dia desc, v.clp_final desc;

comment on view v_tramo_no_aplicado is
  'Ventas de bolívares sobre el umbral de tramo que recibieron una tasa menor a la que les correspondía. Sirve para honrar lo que promete el flyer.';

-- ---------------------------------------------------------------------------
-- COMPROBACIÓN
-- ---------------------------------------------------------------------------
-- Deberían quedar cuatro parámetros nuevos: los tres tramos y el margen del euro.
select clave, valor, descripcion
  from robot_config
 where clave like 'tramo_%'
    or clave like 'margen_%'
 order by clave;
