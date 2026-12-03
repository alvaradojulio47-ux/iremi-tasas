-- ===== IREMI · Cambios sin depósito que SÍ tienen candidato =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Se corre después de IREMI_pares_union.sql, cuando ese ya no devuelve nada porque
-- todo lo que queda tiene más de un candidato posible.
--
-- Lista los cambios sin depósito que tienen al menos un depósito compatible cerca,
-- ordenados por monto (los de arriba son los que más mueven el cuadre), con las
-- opciones que vas a ver al tocar 🔗 Unir en la app.
--
-- Los cambios que NO aparecen en esta lista no tienen ningún depósito candidato:
-- son los que te pagaron en efectivo o salieron por Transf Local. Esos no hay que
-- unirlos con nada.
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
)
select c.dia,
       c.contraparte,
       c.fiat,
       c.monto_fiat,
       c.clp_final                                as esperado,
       count(d.id)                                as candidatos,
       string_agg(d.fecha::text || ' ' || left(d.descripcion, 20) ||
                  ' $' || round(d.abono)::text,
                  '  ·  ' order by abs(d.abono - c.clp_final))  as opciones
  from cambios c
  join depos d
    on d.fecha between c.dia - 2 and c.dia + 3
   and abs(d.abono - c.clp_final) <= greatest(c.clp_final * 0.12, 3000)
 group by c.order_number, c.dia, c.contraparte, c.fiat, c.monto_fiat, c.clp_final
 order by c.clp_final desc;
