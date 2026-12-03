-- ===== IREMI · Pares seguros para unir depósito con cambio =====
--
-- NO ESCRIBE NADA. Solo propone.
--
-- Busca cambios que quedaron sin depósito y depósitos que quedaron sin cambio, y
-- propone los pares donde no hay ninguna duda posible:
--   · el depósito llegó entre el día anterior y dos días después del cambio,
--   · el monto calza dentro de $1.000,
--   · ese cambio tiene UN solo depósito candidato, y ese depósito UN solo cambio.
--
-- Los casos con varios candidatos quedan fuera a propósito: cuando cuatro cambios
-- idénticos compiten por dos depósitos iguales, ningún cálculo puede decidir. Esos
-- se hacen a mano en la app con el botón 🔗 Unir.
--
-- La última columna trae el comando listo para ejecutar ese par.
--
-- Después de unir algunos, volver a correr esta consulta: al salir los unidos del
-- medio, otros cambios quedan con un solo candidato y aparecen recién ahora.
-- Se repite hasta que no devuelva filas.
--
-- Para otro mes, cambiar las cuatro fechas de abajo.

with enlazadas as (
  select distinct unnest(regexp_split_to_array(orden_binance, '\s*[,;]\s*')) as ord
    from banco_movimientos
   where orden_binance is not null
),
cambios as (
  select o.order_number,
         (o.creado at time zone 'America/Santiago')::date as dia,
         o.fiat, o.monto_fiat, o.clp_final, o.contraparte
    from v_ordenes o
   where o.tipo = 'SELL'
     and o.estado = 'COMPLETED'
     and o.clp_final is not null
     and o.creado >= '2026-10-31'
     and o.creado <  '2026-12-01'
     and not exists (select 1 from enlazadas e where e.ord = o.order_number)
),
depos as (
  select b.id, b.fecha, b.descripcion, b.abono
    from banco_movimientos b
   where b.orden_binance is null
     and b.abono > 0
     and b.categoria in ('cambio', 'cambio_sin_orden', 'por_revisar')
     and b.fecha between '2026-10-30' and '2026-12-02'
),
pares as (
  select c.order_number, c.dia, c.contraparte, c.fiat, c.monto_fiat, c.clp_final,
         d.id as banco_id, d.descripcion, d.abono,
         d.abono - c.clp_final as dif
    from cambios c
    join depos d
      on d.fecha between c.dia - 1 and c.dia + 2
     and abs(d.abono - c.clp_final) <= 1000
),
seguros as (
  select p.*
    from pares p
   where (select count(*) from pares x where x.order_number = p.order_number) = 1
     and (select count(*) from pares y where y.banco_id      = p.banco_id)      = 1
)
select dia,
       contraparte,
       fiat,
       monto_fiat,
       clp_final                                  as esperado,
       left(descripcion, 26)                      as quien,
       abono,
       dif,
       round(monto_fiat / nullif(abono, 0), 4)    as tasa_real,
       format('select vincular_deposito(p_banco_id := %s, p_ordenes := array[%L]);',
              banco_id, order_number)             as ejecutar
  from seguros
 order by dia;
