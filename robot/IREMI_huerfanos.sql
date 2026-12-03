-- ===== IREMI · Las dos listas de huérfanos, para cruzarlas =====
--
-- NO ESCRIBE NADA.
--
-- Devuelve en una sola tabla los cambios que no tienen depósito y los depósitos que
-- no tienen cambio, para poder buscar combinaciones: un depósito puede estar pagando
-- dos o tres cambios chicos a la vez, y eso no lo encuentra un cruce de uno a uno.
--
-- Columna 'tipo': CAMBIO o DEPOSITO.
-- Columna 'ref' : el número de orden (cambios) o el id del movimiento (depósitos).
--                 Esos son los dos datos que necesita vincular_deposito().
--
-- Para otro mes, cambiar las fechas.

with enlazadas as (
  select distinct unnest(regexp_split_to_array(orden_binance, '\s*[,;]\s*')) as ord
    from banco_movimientos
   where orden_binance is not null
)
select 'CAMBIO'                                           as tipo,
       o.order_number                                     as ref,
       (o.creado at time zone 'America/Santiago')::date   as fecha,
       o.fiat                                             as moneda,
       o.monto_fiat                                       as monto_moneda,
       o.clp_final                                        as monto_clp,
       coalesce(o.contraparte, '')                        as quien
  from v_ordenes o
 where o.tipo = 'SELL'
   and o.estado = 'COMPLETED'
   and coalesce(o.revision, '') not in ('gasto', 'transf_local')
   and o.creado >= '2026-10-31'
   and o.creado <  '2026-12-01'
   and not exists (select 1 from enlazadas e where e.ord = o.order_number)

union all

select 'DEPOSITO',
       b.id::text,
       b.fecha,
       null,
       null,
       b.abono,
       left(b.descripcion, 26)
  from banco_movimientos b
 where b.orden_binance is null
   and b.abono > 0
   and b.categoria in ('cambio', 'cambio_sin_orden', 'por_revisar')
   and b.fecha between '2026-10-29' and '2026-12-03'

 order by 1, 3, 6 desc;
