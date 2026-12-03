-- ===== IREMI · Cambios a los que les falta plata (pagados a medias) =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Quedan 4 depósitos sueltos que no calzan con NINGÚN cambio libre:
--       4247  $414.000  BARRIOS FALCON
--       4353  $10.000   BARRIOS FALCON
--       4338  $10.000   CHIRINOS
--       4411  $38.760   VELIZ RAMOS
--   Si esos depósitos son cambios reales, el cambio que pagan ya tiene OTRO
--   depósito pegado y quedó debiendo la diferencia. Esta consulta busca
--   justamente eso: cambios donde la suma de lo depositado es MENOR que el
--   valor del cambio.
--
-- Cómo leerla:
--   'falta' es cuánto le falta a ese cambio. Si un 'falta' coincide con uno de
--   los montos de arriba, ese es el par.
--
-- Para otro mes, cambiar las dos fechas del final.

with enl as (
  select b.id as banco_id, b.fecha, b.abono, b.descripcion,
         u.ord
    from banco_movimientos b
    cross join lateral unnest(regexp_split_to_array(b.orden_binance, '\s*[,;]\s*')) u(ord)
   where b.abono > 0
     and b.orden_binance is not null
     and u.ord <> ''
),
val as (
  select e.*,
         coalesce(o.clp_manual, o.clp, 0)                   as clp_ord,
         (o.creado at time zone 'America/Santiago')::date   as dia_cambio,
         o.fiat, o.monto_fiat, o.contraparte
    from enl e
    join robot_ordenes o on o.order_number = e.ord
),
-- cuánto de cada depósito le toca a este cambio (un depósito puede pagar varios)
rep as (
  select v.*,
         sum(v.clp_ord) over (partition by v.banco_id) as clp_dep,
         count(*)       over (partition by v.banco_id) as n_ord
    from val v
),
por_cambio as (
  select r.ord,
         max(r.dia_cambio)  as dia_cambio,
         max(r.fiat)        as moneda,
         max(r.monto_fiat)  as monto_moneda,
         max(r.contraparte) as cliente,
         max(r.clp_ord)     as vale,
         sum(case when r.clp_dep > 0 then r.abono * r.clp_ord / r.clp_dep
                  else r.abono / r.n_ord end)                  as recibido,
         count(*)                                              as n_depositos,
         string_agg(r.banco_id::text || ' (' || to_char(r.fecha,'DD/MM') || ' $'
                    || to_char(r.abono,'FM999G999G999') || ')', ' + '
                    order by r.fecha)                          as depositos
    from rep r
   group by r.ord
)
select dia_cambio,
       cliente,
       moneda,
       monto_moneda,
       vale,
       round(recibido)          as recibido,
       round(vale - recibido)   as falta,
       n_depositos,
       depositos,
       ord                      as order_number
  from por_cambio
 where vale - recibido >= 1000
   and dia_cambio between '2026-10-01' and '2026-12-03'
 order by (vale - recibido) desc;
