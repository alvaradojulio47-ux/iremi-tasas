-- ===== IREMI · Todas las uniones de noviembre y su diferencia =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Ver qué depósito quedó unido a qué cambio, y cuánto sobra o falta en cada
--   uno. A diferencia del cálculo que usa el cuadre, este mira TODAS las
--   categorías de depósito (incluida 'cambio_sin_orden'), así que no se le
--   escapa ninguna.
--
-- Cómo leerla:
--   'vale'     = lo que vale el cambio en pesos.
--   'recibido' = lo que entró al banco por ese cambio.
--   'dif'      = recibido − vale.  Positivo = entró de más.  Negativo = falta.
--   'desvio'   = cuánto se aleja la tasa que resulta de la que publicaste ese
--                día. Sobre 3% es sospechoso: ese par probablemente está mal.
--
--   Las filas con dif distinto de cero son las que vale la pena mirar.

with enl as (
  select b.id as banco_id, b.fecha, b.abono, b.categoria, b.descripcion, u.ord
    from banco_movimientos b
    cross join lateral unnest(regexp_split_to_array(b.orden_binance, '\s*[,;]\s*')) u(ord)
   where b.abono > 0
     and b.orden_binance is not null
     and u.ord <> ''
),
val as (
  select e.*,
         coalesce(o.clp_manual, o.clp, 0)                 as clp_ord,
         (o.creado at time zone 'America/Santiago')::date as dia,
         o.fiat, o.monto_fiat, o.contraparte
    from enl e
    join robot_ordenes o on o.order_number = e.ord
),
rep as (
  select v.*,
         sum(v.clp_ord) over (partition by v.banco_id) as clp_dep,
         count(*)       over (partition by v.banco_id) as n_ord
    from val v
),
por_cambio as (
  select r.ord,
         max(r.dia)         as dia,
         max(r.contraparte) as nick,
         max(r.fiat)        as moneda,
         max(r.monto_fiat)  as monto_moneda,
         max(r.clp_ord)     as vale,
         sum(r.abono)       as abono_total,
         sum(case when r.clp_dep > 0 then r.abono * r.clp_ord / r.clp_dep
                  else r.abono / r.n_ord end)            as recibido,
         string_agg(distinct r.categoria, ', ')          as categorias,
         string_agg(r.banco_id::text || ' (' || to_char(r.fecha,'DD/MM') || ' $'
                    || to_char(r.abono,'FM999G999G999') || ')', ' + '
                    order by r.banco_id::text)           as depositos
    from rep r
   group by r.ord
)
select p.dia,
       p.nick,
       p.moneda,
       p.monto_moneda,
       p.vale,
       round(p.recibido)            as recibido,
       round(p.recibido - p.vale)   as dif,
       case when t.valor > 0 and p.abono_total > 0
            then round(100 * abs((p.monto_moneda / p.abono_total) / t.valor - 1), 1)
       end                          as desvio_pct,
       p.categorias,
       p.depositos,
       p.ord                        as order_number
  from por_cambio p
  left join lateral tasa_para(p.moneda, p.dia) t on true
 where p.dia between '2026-11-01' and '2026-11-30'
   and abs(p.recibido - p.vale) >= 1
 order by abs(p.recibido - p.vale) desc;
