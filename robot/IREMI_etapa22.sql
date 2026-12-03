-- ===== APP IREMI · ETAPA 22: la diferencia de las uniones se calcula por cambio =====
--
-- El problema (encontrado el 03-dic-2026):
--   El cuadre de noviembre mostraba "4 depósitos unidos que valen más o menos que sus
--   cambios: −$455.000". Al mirarlos:
--       25.000 + 210.000 = 235.000  → los dos pagan el mismo cambio de 235.000
--       70.000 + 150.000 = 220.000  → los dos pagan el mismo cambio de 220.000
--   Son dos cambios pagados con dos depósitos cada uno, perfectamente cuadrados.
--
--   El cálculo recorría los DEPÓSITOS y comparaba cada uno contra el valor completo
--   del cambio al que está unido. Con dos depósitos por cambio, el de 25.000 aparecía
--   debiendo 210.000 y el de 210.000 debiendo 25.000. Los $455.000 no faltaban.
--
-- La solución: repartir cada depósito entre los cambios que paga, en proporción a lo
-- que vale cada uno, y comparar POR CAMBIO. Eso resuelve los dos casos que existen en
-- los datos: varios depósitos para un cambio, y un depósito para varios cambios.
--
-- Esta etapa NO reescribe estado_caja. Lee la versión instalada, cambia solo ese
-- bloque y la vuelve a grabar; todo lo demás queda idéntico. Si no encuentra el
-- bloque, no toca nada y avisa.
--
-- Se puede correr más de una vez.

do $etapa22$
declare
  src   text;
  ini   text := 'select count(*), coalesce(sum(b.abono - s.clp), 0) into uni_n, uni_dif';
  fin   text := 'and abs(b.abono - s.clp) >= 1;';
  i     int;
  j     int;
  nuevo text := $nuevo$select count(*) filter (where abs(a.recibido - a.clp_ord) >= 1),
         coalesce(sum(a.recibido - a.clp_ord), 0)
    into uni_n, uni_dif
  from (
    with enl as (
      select b.id as banco_id, b.abono, u.ord
        from banco_movimientos b
        cross join lateral unnest(regexp_split_to_array(b.orden_binance, '\s*[,;]\s*')) u(ord)
       where b.fecha between p_desde and p_hasta and b.abono > 0
         and b.categoria = 'cambio' and b.orden_binance is not null and u.ord <> ''),
    val as (
      select e.banco_id, e.abono, e.ord, coalesce(o.clp_manual, o.clp, 0) as clp_ord
        from enl e join robot_ordenes o on o.order_number = e.ord),
    rep as (
      select v.*,
             sum(v.clp_ord) over (partition by v.banco_id) as clp_dep,
             count(*)       over (partition by v.banco_id) as n_ord
        from val v)
    select r.ord,
           max(r.clp_ord) as clp_ord,
           sum(case when r.clp_dep > 0 then r.abono * r.clp_ord / r.clp_dep
                    else r.abono / r.n_ord end) as recibido
      from rep r group by r.ord) a;$nuevo$;
begin
  select pg_get_functiondef(p.oid) into src
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where p.proname = 'estado_caja' and n.nspname = 'public';

  if src is null then
    raise exception 'No encuentro la función estado_caja. ¿Falta correr IREMI_etapa15.sql?';
  end if;

  if position('a.recibido - a.clp_ord' in src) > 0 then
    raise notice 'Ya estaba corregida. No toco nada.';
    return;
  end if;

  i := position(ini in src);
  j := position(fin in src);
  if i = 0 or j = 0 or j < i then
    raise exception 'No encuentro el bloque del cálculo de uniones. No cambié nada.';
  end if;

  execute substr(src, 1, i - 1) || nuevo || substr(src, j + length(fin));
  raise notice 'Listo: la diferencia de uniones ahora se calcula por cambio.';
end $etapa22$;

-- Comprobación: 'uniones_dif' debería quedar en 0 (o muy cerca) para noviembre,
-- y 'total_dif' mejorar en esos $455.000.
select (estado_caja('2026-11-01','2026-11-30')->'clientes'->>'uniones_dif')   as uniones_dif,
       (estado_caja('2026-11-01','2026-11-30')->'clientes'->>'uniones_dif_n') as uniones_n,
       (estado_caja('2026-11-01','2026-11-30')->'resumen' ->>'total_dif')     as total_dif;
