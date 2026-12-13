-- ===== IREMI · ¿A qué margen se quedan los clientes y a cuál se van? =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- La idea:
--   Cada fila de tasas_diarias guarda la tasa que publicaste Y el mercado de ese
--   momento (campo 'mercado'). Con eso se puede calcular, día por día, qué
--   porcentaje le estabas cobrando al cliente por encima de la paridad.
--
--       paridad = (moneda por USDT) ÷ (CLP por USDT)
--       margen  = 1 − tu_tasa ÷ paridad
--
--   Cruzando eso con cuántos cambios hiciste cada día se ve lo que importa:
--   en qué nivel de margen el cliente se queda y en cuál deja de venir.
--
-- Cómo leerla:
--   'margen_prom' es el promedio del mes para ese par.
--   'cambios' y 'clp_vendido' son lo que efectivamente se movió.
--   Lee las dos columnas juntas: si el margen sube y el volumen cae, te pasaste.

with tasas as (
  select t.fecha,
         (t.mercado->>'clp')::numeric as mkt_clp,
         v.par, v.tasa, v.mkt
    from tasas_diarias t
    cross join lateral (values
      ('VES', t.ves::numeric, (t.mercado->>'ves')::numeric),
      ('COP', t.cop::numeric, (t.mercado->>'cop')::numeric),
      ('PEN', t.pen::numeric, (t.mercado->>'pen')::numeric),
      ('EUR', t.eur::numeric, (t.mercado->>'eur')::numeric),
      ('MXN', t.mxn::numeric, (t.mercado->>'mxn')::numeric),
      ('ARS', t.ars::numeric, (t.mercado->>'ars')::numeric)
    ) as v(par, tasa, mkt)
   where t.fecha >= '2026-09-01'
     and t.mercado is not null
),
margen as (
  select fecha, par,
         tasa,
         mkt / nullif(mkt_clp, 0)                              as paridad,
         100 * (1 - tasa / nullif(mkt / nullif(mkt_clp,0), 0)) as margen_pct
    from tasas
   where tasa is not null and mkt is not null and mkt_clp is not null
),
ops as (
  select (o.creado at time zone 'America/Santiago')::date as dia,
         o.fiat                                           as par,
         count(*)                                         as n,
         sum(o.clp_final)                                 as clp
    from v_ordenes o
   where o.tipo   = 'SELL'
     and o.estado = 'COMPLETED'
     and coalesce(o.revision, '') not in ('gasto', 'transf_local')
     and o.creado >= '2026-09-01'
   group by 1, 2
)
select to_char(m.fecha, 'YYYY-MM')              as mes,
       m.par,
       count(*)                                 as dias_con_tasa,
       round(avg(m.margen_pct), 2)              as margen_prom,
       round(min(m.margen_pct), 2)              as margen_min,
       round(max(m.margen_pct), 2)              as margen_max,
       coalesce(sum(o.n), 0)                    as cambios,
       round(coalesce(sum(o.n), 0)::numeric
             / nullif(count(*), 0), 2)          as cambios_por_dia,
       round(coalesce(sum(o.clp), 0))           as clp_vendido
  from margen m
  left join ops o on o.dia = m.fecha and o.par = m.par
 group by 1, 2
 order by m.par, mes;
