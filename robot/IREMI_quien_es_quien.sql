-- ===== IREMI · ¿Quién es quién? Historial de los 4 depositantes sueltos =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Quedaron 4 depósitos sin pareja: BARRIOS $414.000 y $10.000, CHIRINOS $10.000
--   y VELIZ $38.760. Ninguno calza con un cambio libre ni es el pedazo que le
--   faltaba a otro cambio.
--
--   Pero estos son clientes habituales: ya tienen OTROS depósitos tuyos unidos a
--   cambios. Esta consulta muestra todos sus depósitos de los últimos 6 meses y,
--   al lado, el nick de Binance del cambio al que quedó unido cada uno.
--
--   Si BARRIOS siempre paga los cambios de un mismo nick, entonces los $414.000
--   pagan cambios de ese mismo nick, y hay que ir a buscarlos ahí — aunque sean
--   posteriores al depósito (cliente que deja plata adelantada).
--
-- Cómo leerla:
--   'nick_binance' vacío = ese depósito todavía no está unido a nada.
--   Mira los que SÍ tienen nick: ese es el cliente real detrás del nombre del banco.

with enl as (
  select b.id,
         b.fecha,
         b.abono,
         left(b.descripcion, 40) as descripcion,
         b.categoria,
         u.ord
    from banco_movimientos b
    left join lateral unnest(regexp_split_to_array(b.orden_binance, '\s*[,;]\s*')) u(ord)
      on true
   where b.abono > 0
     and b.fecha >= current_date - 180
     and (   b.descripcion ilike '%BARRIOS%'
          or b.descripcion ilike '%CHIRINOS%'
          or b.descripcion ilike '%VELIZ%')
)
select e.fecha,
       e.descripcion,
       e.abono,
       e.categoria,
       coalesce(o.contraparte, '—')                                   as nick_binance,
       o.fiat                                                         as moneda,
       o.monto_fiat                                                   as monto_moneda,
       (o.creado at time zone 'America/Santiago')::date                as dia_cambio,
       e.id                                                           as banco_id
  from enl e
  left join robot_ordenes o on o.order_number = e.ord
 order by e.descripcion, e.fecha;
