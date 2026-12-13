-- ===== IREMI · Margen real por par y por mes =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- La pregunta que responde:
--   De cada peso que entra por un cambio a Venezuela, Colombia o Perú,
--   ¿cuánto queda después de pagar el USDT que se entregó?
--
-- Cómo se calcula:
--   ganancia   = lo que cobraste en pesos − (USDT entregados × lo que te costó ese USDT)
--   margen_pct = ganancia ÷ lo que cobraste, en porcentaje
--
--   El costo del USDT (costo_usdt) es el precio real al que lo compraste, no una
--   referencia de mercado. Por eso este margen es el de verdad, no el teórico.
--
-- Cómo leerla:
--   'tasa_efectiva' es a cuánto le vendiste la moneda extranjera en promedio
--   (moneda por cada peso chileno). Sirve para comparar meses entre sí.
--   Un margen bajo no siempre es malo si el volumen es alto; mira las dos
--   columnas juntas.

select to_char((o.creado at time zone 'America/Santiago')::date, 'YYYY-MM')   as mes,
       o.fiat                                                                as par,
       count(*)                                                              as cambios,
       round(sum(o.monto_fiat))                                              as monto_moneda,
       round(sum(o.clp_final))                                               as cobrado_clp,
       round(sum(o.usdt), 2)                                                 as usdt_entregado,
       round(avg(o.costo_usdt))                                              as costo_usdt_prom,
       round(sum(o.clp_final) - sum(o.usdt * o.costo_usdt))                  as ganancia,
       round(100 * (sum(o.clp_final) - sum(o.usdt * o.costo_usdt))
             / nullif(sum(o.clp_final), 0), 2)                               as margen_pct,
       round(sum(o.monto_fiat) / nullif(sum(o.clp_final), 0), 5)             as tasa_efectiva
  from v_ordenes o
 where o.tipo   = 'SELL'
   and o.estado = 'COMPLETED'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-09-01'
   and o.clp_final is not null
   and o.costo_usdt is not null
 group by 1, 2

union all

-- fila de cierre por par, para ver el acumulado de cada uno
select 'TOTAL',
       o.fiat,
       count(*),
       round(sum(o.monto_fiat)),
       round(sum(o.clp_final)),
       round(sum(o.usdt), 2),
       round(avg(o.costo_usdt)),
       round(sum(o.clp_final) - sum(o.usdt * o.costo_usdt)),
       round(100 * (sum(o.clp_final) - sum(o.usdt * o.costo_usdt))
             / nullif(sum(o.clp_final), 0), 2),
       round(sum(o.monto_fiat) / nullif(sum(o.clp_final), 0), 5)
  from v_ordenes o
 where o.tipo   = 'SELL'
   and o.estado = 'COMPLETED'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-09-01'
   and o.clp_final is not null
   and o.costo_usdt is not null
 group by o.fiat

 order by par, mes;
