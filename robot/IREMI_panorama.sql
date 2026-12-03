-- ===== IREMI · La foto completa: qué queda suelto, mes por mes =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Responder de una sola mirada: ¿me queda algo por unir, o lo que falta es
--   cargar cartolas?
--
-- Cómo leerla, fila por fila:
--
--   Si en un mes hay cambios sin depósito Y depósitos sin cambio
--      -> hay trabajo que hacer en la app: Banco > Revisión > 🔗 Unir.
--         Ojo: el depósito puede estar en el mes siguiente (el cliente paga
--         después), así que mira también la fila de abajo.
--
--   Si hay cambios sin depósito y NINGÚN depósito suelto
--      -> no hay nada que unir. Falta cargar la cartola de ese mes o del
--         siguiente, o ese cliente pagó en efectivo / todavía no paga.
--
--   Si hay depósitos sin cambio y ningún cambio suelto
--      -> entró plata que no corresponde a una venta: aporte, devolución,
--         o una venta por Binance Pay (esas no generan orden, nunca van a
--         tener con qué unirse).
--
-- 'cartola_hasta' te dice hasta qué día tienes cargado el banco en ese mes.
-- Si está muy atrás respecto al fin de mes, ahí está tu respuesta.

with enlazadas as (
  select distinct unnest(regexp_split_to_array(orden_binance, '\s*[,;]\s*')) as ord
    from banco_movimientos
   where orden_binance is not null
),
sueltos as (
  -- cambios que no tienen depósito
  select to_char((o.creado at time zone 'America/Santiago')::date, 'YYYY-MM') as mes,
         'C'                                   as que,
         coalesce(o.clp_manual, o.clp, 0)      as monto
    from robot_ordenes o
   where o.tipo   = 'SELL'
     and o.estado = 'COMPLETED'
     and coalesce(o.revision, '') not in ('gasto', 'transf_local')
     and o.creado >= '2026-09-01'
     and not exists (select 1 from enlazadas e where e.ord = o.order_number)

  union all

  -- depósitos que no tienen cambio
  select to_char(b.fecha, 'YYYY-MM'),
         'D',
         b.abono
    from banco_movimientos b
   where b.abono > 0
     and b.orden_binance is null
     and b.categoria in ('cambio', 'cambio_sin_orden', 'por_revisar')
     and b.fecha >= '2026-09-01'
),
banco as (
  select to_char(fecha, 'YYYY-MM') as mes, max(fecha) as cartola_hasta
    from banco_movimientos
   where fecha >= '2026-09-01'
   group by 1
)
select s.mes,
       count(*) filter (where s.que = 'C')                      as cambios_sin_deposito,
       sum(s.monto) filter (where s.que = 'C')                  as cambios_clp,
       count(*) filter (where s.que = 'D')                      as depositos_sin_cambio,
       sum(s.monto) filter (where s.que = 'D')                  as depositos_clp,
       b.cartola_hasta,
       case when count(*) filter (where s.que = 'D') = 0
                 and count(*) filter (where s.que = 'C') > 0
            then 'falta cartola o pago'
            when count(*) filter (where s.que = 'D') > 0
                 and count(*) filter (where s.que = 'C') > 0
            then '>>> HAY QUE UNIR <<<'
            when count(*) filter (where s.que = 'D') > 0
            then 'plata sin venta: revisar'
            else 'limpio'
       end                                                      as que_hacer
  from sueltos s
  left join banco b on b.mes = s.mes
 group by s.mes, b.cartola_hasta
 order by s.mes;
