-- ===== IREMI · Órdenes sin depósito, SIN NINGÚN FILTRO =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Quedan 4 depósitos sin cambio, y ya sabemos que esa plata no se devolvió:
--       4247  $414.000  BARRIOS  (04/11)   -> el cambio debería ser del 03 o 04/11
--       4338  $10.000   CHIRINOS (16/11)
--       4353  $10.000   BARRIOS  (17/11)
--       4411  $38.760   VELIZ    (27/11)
--
--   Todas mis búsquedas anteriores usaban la lista "limpia" de cambios: solo
--   órdenes COMPLETED, solo ventas, y sin las marcadas como gasto o traspaso.
--   Si la orden que buscamos quedó cancelada a medias, marcada con una revisión,
--   o con otro estado, esa lista nunca me la mostró.
--
--   Esta consulta saca TODO lo que no tiene depósito, sin filtrar nada.
--
-- Cómo leerla:
--   BARRIOS deposita como un 5% más de lo que vale en bolívares, así que el
--   cambio de los $414.000 debería andar por los 390.000 Bs.
--   Mira sobre todo las filas del 03 y 04 de noviembre.
--   'estado' y 'revision' te dicen por qué esa orden estaba escondida.

with enlazadas as (
  select distinct unnest(regexp_split_to_array(orden_binance, '\s*[,;]\s*')) as ord
    from banco_movimientos
   where orden_binance is not null
)
select (o.creado at time zone 'America/Santiago')::date   as dia,
       o.tipo,
       o.estado,
       coalesce(o.revision, '—')                          as revision,
       o.fiat                                             as moneda,
       o.monto_fiat                                       as monto_moneda,
       o.clp,
       o.clp_manual,
       coalesce(o.contraparte, '')                        as nick,
       o.order_number
  from robot_ordenes o
 where o.creado >= '2026-11-01'
   and o.creado <  '2026-12-01'
   and not exists (select 1 from enlazadas e where e.ord = o.order_number)
 order by dia, coalesce(o.clp_manual, o.clp, 0) desc;
