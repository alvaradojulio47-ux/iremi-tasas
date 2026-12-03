-- ===== IREMI · Pares seguros para unir depósito con cambio =====
--
-- NO ESCRIBE NADA. Solo propone. La última columna trae el comando listo.
--
-- Propone unir un cambio con un depósito solo cuando no hay duda posible:
--
--   1. El depósito llegó entre 2 días antes y 3 días después del cambio.
--   2. La TASA QUE RESULTA (monto en moneda extranjera ÷ lo depositado) queda a
--      menos de 3% de la tasa que publicaste ese día.
--   3. Ese cambio tiene UN solo depósito que cumple, y ese depósito UN solo cambio.
--
-- El punto 2 es el importante y reemplaza al criterio de "monto parecido", que se
-- equivocaba: un cambio con monto puesto a mano puede calzar exacto con un depósito
-- y aun así ser de otro cliente. La tasa no miente — si al unirlos el dólar o el
-- bolívar quedan lejos de lo que cotizaste, ese par está mal.
--
-- Cuando deja de devolver filas, lo que queda tiene más de un candidato y se decide
-- a mano en la app: Banco → Revisión → Órdenes sin depósito → 🔗 Unir.
--
-- Para otro mes, cambiar las cuatro fechas.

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
     and o.monto_fiat is not null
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
     and b.fecha between '2026-10-29' and '2026-12-03'
),
pares as (
  select c.order_number, c.dia, c.contraparte, c.fiat, c.monto_fiat, c.clp_final,
         d.id as banco_id, d.fecha as dia_dep, d.descripcion, d.abono,
         c.monto_fiat / d.abono                      as tasa_real,
         t.valor                                     as tasa_publicada,
         abs((c.monto_fiat / d.abono) / t.valor - 1) as desvio
    from cambios c
    cross join lateral tasa_para(c.fiat, c.dia) t
    join depos d
      on d.fecha between c.dia - 2 and c.dia + 3
   where t.valor > 0
     and abs((c.monto_fiat / d.abono) / t.valor - 1) <= 0.03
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
       left(descripcion, 24)                      as quien,
       abono,
       round(tasa_real, 5)                        as tasa_real,
       round(tasa_publicada, 5)                   as tasa_pub,
       round(100 * desvio, 1)                     as desvio_pct,
       format('select vincular_deposito(p_banco_id := %s, p_ordenes := array[%L]);',
              banco_id, order_number)             as ejecutar
  from seguros
 order by desvio;
