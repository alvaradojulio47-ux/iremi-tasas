-- ===== IREMI · Registrar la venta directa en USDT del 04-nov-2026 =====
--
-- Qué pasó:
--   El 04-nov-2026 se le enviaron 391,02 USDT directo desde la cuenta Spot al
--   usuario Lilibirardi17 (lilianabirardi@hotmail.com), por transferencia interna
--   de Binance. No fue una orden P2P, así que NO generó orden y el robot nunca
--   pudo verla. El cliente pagó $414.000, que entraron al banco como el depósito
--   4247 de BARRIOS FALCON (revendedora).
--
--   Para el sistema, hasta ahora: salieron 391 USDT sin motivo y entraron
--   $414.000 sin cambio. Las dos mitades de la misma operación, sueltas.
--
-- Qué hace esto:
--   1. Crea la operación usando el ID de la transferencia como número de orden.
--   2. Une el depósito 4247 a esa operación.
--
--   Tasa que resulta: $414.000 ÷ 391,02 USDT = 1.058,77 CLP por USDT.
--
-- Se puede correr más de una vez: si ya existe, no la duplica.
--
-- OJO: el robot lee Binance cada 30 minutos. Esta fila NO viene de Binance.
--      Después del próximo ciclo hay que verificar que siga ahí (abajo está
--      la consulta de comprobación).

insert into robot_ordenes (
  order_number, cuenta, tipo, estado, fiat, monto_fiat, usdt,
  clp, precio, comision, metodo_clp, revision, contraparte, nota,
  creado, actualizado
)
values (
  '463638221419724800',          -- ID de la transferencia interna de Binance
  'JULIO',
  'SELL',
  'COMPLETED',
  'USDT',                        -- el cliente recibió USDT, no moneda extranjera
  391.02,
  391.02,
  414000,
  1058.77,                       -- 414000 / 391.02
  0,
  'usdt_directo',
  'cambio',
  'Lilibirardi17',
  'Venta directa en USDT por transferencia interna de Binance (no genera orden P2P). Cliente: lilianabirardi@hotmail.com. Pagado con el deposito 4247 de BARRIOS FALCON del 04/11/2026.',
  '2026-11-04T12:00:00-03:00',
  now()
)
on conflict (order_number) do nothing;

-- Unir el depósito del banco a la operación recién creada.
select vincular_deposito(p_banco_id := 4247,
                         p_ordenes  := array['463638221419724800']);

-- ---------------------------------------------------------------------------
-- COMPROBACIÓN (correr también dentro de una hora, para ver si el robot la borró)
-- ---------------------------------------------------------------------------
select o.order_number,
       o.creado::date   as dia,
       o.cuenta,
       o.fiat,
       o.usdt,
       o.clp,
       o.metodo_clp,
       o.contraparte,
       b.id             as deposito,
       b.abono
  from robot_ordenes o
  left join banco_movimientos b on b.orden_binance like '%' || o.order_number || '%'
 where o.order_number = '463638221419724800';
