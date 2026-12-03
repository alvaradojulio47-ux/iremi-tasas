-- ===== IREMI · Cruce de Mercado Pago contra el banco y los cambios =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- El hallazgo (03-dic-2026):
--   Algunos clientes siguen pagando a la cuenta vieja de Mercado Pago. Julio
--   vacía esa cuenta hacia BancoEstado, y el depósito llega con el nombre
--   "inversiones iremi spa" — así que el sistema lo clasifica como aporte
--   propio cuando en realidad es plata de clientes.
--
--   Desde septiembre fueron solo 4 traspasos:
--       01/11  $355.000  = $260.000 de un cliente (pagó el 21/10) + $95.000 de saldo viejo
--       12/11  $195.000  = cliente que pagó el 05/11
--       23/11  $10.000   = MORALES NOGUERA PATRICIA ANDREINA, pagó el 21/11
--       29/11  $50.000   = ANALIZ COROMOTO CONIGLIARO, pagó el 28/11
--
-- Esta consulta trae dos cosas en una sola tabla:
--   A) esos 4 depósitos, para ver cómo están clasificados hoy;
--   B) los cambios que no tienen depósito, para buscarles pareja.
--
-- La columna 'bloque' separa las dos partes.

select 'A · DEPOSITOS DE MERCADO PAGO'        as bloque,
       b.fecha::text                          as fecha,
       left(b.descripcion, 38)                as detalle,
       b.abono                                as monto,
       b.categoria                            as estado,
       b.id::text                             as ref
  from banco_movimientos b
 where b.abono in (355000, 195000, 10000, 50000)
   and b.fecha between '2026-10-28' and '2026-12-03'
   and (   b.descripcion ilike '%IREMI%'
        or b.categoria = 'traspaso_propio')

union all

select 'B · CAMBIOS SIN DEPOSITO',
       (o.creado at time zone 'America/Santiago')::date::text,
       coalesce(o.contraparte, '') || ' · ' || o.fiat || ' '
         || to_char(o.monto_fiat, 'FM999G999G999'),
       coalesce(o.clp_manual, o.clp, 0),
       coalesce(o.revision, '—'),
       o.order_number
  from robot_ordenes o
 where o.tipo   = 'SELL'
   and o.estado = 'COMPLETED'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-10-01'
   and o.creado <  '2026-12-01'
   and not exists (
         select 1
           from banco_movimientos m,
                lateral unnest(regexp_split_to_array(m.orden_binance, '\s*[,;]\s*')) u(ord)
          where m.orden_binance is not null
            and u.ord = o.order_number)

 order by bloque, fecha;
