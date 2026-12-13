-- ===== IREMI · Cómo se reparten hoy las ventas por monto =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Antes de pasar de 2 tramos de tasa a 3 hay que saber dos cosas:
--
--   A) Cómo decide hoy el sistema si una venta va a tasa normal o preferencial.
--      Si es por monto, los 'preferencial' deberían estar todos por encima de un
--      corte (hoy $200.000 según el flyer). Si aparecen mezclados, la regla es otra.
--
--   B) Cuántas ventas caen en cada tramo nuevo, para saber qué cuesta el cambio.
--
-- Cómo leerla:
--   Bloque A: por cada método, el monto más chico, el más grande y la mediana.
--             Si 'preferencial' tiene un mínimo limpio en $200.000, es por monto.
--   Bloque B: las ventas de los últimos 3 meses repartidas en los tramos nuevos.

select 'A · COMO SE ASIGNA HOY'                       as bloque,
       coalesce(o.metodo_clp, '(sin metodo)')         as detalle,
       count(*)                                       as ventas,
       round(min(o.clp_final))                        as monto_min,
       round(percentile_cont(0.5) within group (order by o.clp_final)) as monto_mediana,
       round(max(o.clp_final))                        as monto_max,
       round(sum(o.clp_final))                        as total_clp
  from v_ordenes o
 where o.tipo   = 'SELL'
   and o.estado = 'COMPLETED'
   and o.fiat   = 'VES'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-09-01'
   and o.clp_final is not null
 group by 2

union all

select 'B · TRAMOS NUEVOS',
       case when o.clp_final >= 250000 then '3 · desde $250.000  (+1,8 puntos)'
            when o.clp_final >= 150000 then '2 · desde $150.000  (+1 punto)'
            when o.clp_final >=  10000 then '1 · desde $10.000   (normal)'
            else '0 · bajo $10.000'
       end,
       count(*),
       round(min(o.clp_final)),
       round(percentile_cont(0.5) within group (order by o.clp_final)),
       round(max(o.clp_final)),
       round(sum(o.clp_final))
  from v_ordenes o
 where o.tipo   = 'SELL'
   and o.estado = 'COMPLETED'
   and o.fiat   = 'VES'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-09-01'
   and o.clp_final is not null
 group by 2

 order by bloque, detalle;
