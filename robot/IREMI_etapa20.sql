-- ===== APP IREMI · ETAPA 20: las tasas dejan de leer todo el historial =====
--
-- El problema (29/11/2026): el flyer a veces no se generaba y la app mostraba
-- "⚠ Sin datos de Binance". No estaba roto: estaba lento.
--
-- v_mercado_actual estaba escrita como:
--     select distinct on (fiat) ... from precios_mercado order by fiat, fecha desc
-- es decir, para devolver 11 filas (la última foto de cada moneda) la base tenía que
-- recorrer y ordenar TODO el historial de precios. Medido: 96.632 filas y 3.582 ms en
-- el editor, sin las reglas de seguridad; desde la app, con RLS, bastante más. A veces
-- alcanzaba a responder antes de que la app se cansara y a veces no. Y empeoraba solo:
-- el robot agrega ~530 filas al día.
--
-- La solución: una tabla chica con una fila por moneda, que el propio robot mantiene al
-- día sin esfuerzo (se actualiza sola cada vez que se guarda un precio). La vista
-- v_mercado_actual pasa a leer de ahí, así que la app, el asistente y todo lo demás
-- siguen funcionando igual sin cambiar una línea.
--
-- No borra nada: el historial completo sigue intacto en precios_mercado.
-- Se puede correr más de una vez. Va después de la etapa 19.

-- ── 1) La foto actual, una fila por moneda ─────────────────────────────────
-- Se crea desde precios_mercado para heredar exactamente los mismos tipos.
-- Si ya existe no se toca, porque la vista depende de ella: borrarla se la llevaría
-- por delante y la segunda corrida de esta etapa fallaría.
do $$
begin
  if to_regclass('public.mercado_ahora') is null then
    execute 'create table mercado_ahora as
               select distinct on (fiat) fiat, lado, fecha, mejor, mediana_3_8, detalle
                 from precios_mercado order by fiat, fecha desc';
    execute 'alter table mercado_ahora add primary key (fiat)';
  end if;
end $$;

-- Se pone al día con el historial. Esta es la única consulta pesada de la etapa y
-- corre una sola vez; también sirve para tapar cualquier hueco si el robot guardó
-- precios mientras el disparador no estaba puesto.
insert into mercado_ahora as m (fiat, lado, fecha, mejor, mediana_3_8, detalle)
select distinct on (fiat) fiat, lado, fecha, mejor, mediana_3_8, detalle
  from precios_mercado order by fiat, fecha desc
on conflict (fiat) do update
   set lado        = excluded.lado,
       fecha       = excluded.fecha,
       mejor       = excluded.mejor,
       mediana_3_8 = excluded.mediana_3_8,
       detalle     = excluded.detalle
 where excluded.fecha >= m.fecha;

-- Precios públicos de Binance, no datos del negocio: mismos permisos que tenía la vista.
grant select on mercado_ahora to authenticated;
revoke all on mercado_ahora from anon;

-- ── 2) Se mantiene sola ────────────────────────────────────────────────────
-- Cada vez que el robot guarda un precio, esta tabla queda al día. Son 11 filas por
-- corrida, así que el costo es imperceptible; y nunca retrocede a un precio más viejo.
create or replace function _mercado_ahora_sync()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into mercado_ahora as m (fiat, lado, fecha, mejor, mediana_3_8, detalle)
       values (new.fiat, new.lado, new.fecha, new.mejor, new.mediana_3_8, new.detalle)
  on conflict (fiat) do update
       set lado        = excluded.lado,
           fecha       = excluded.fecha,
           mejor       = excluded.mejor,
           mediana_3_8 = excluded.mediana_3_8,
           detalle     = excluded.detalle
     where excluded.fecha >= m.fecha;
  return new;
end $$;

drop trigger if exists trg_mercado_ahora on precios_mercado;
create trigger trg_mercado_ahora
after insert on precios_mercado
for each row execute function _mercado_ahora_sync();

-- ── 3) La vista de siempre, ahora leyendo la tabla chica ───────────────────
-- Mismo nombre, mismas columnas, mismo contenido. La app no cambia.
create or replace view v_mercado_actual with (security_invoker = true) as
  select fiat, lado, fecha, mejor, mediana_3_8, detalle from mercado_ahora;

revoke all on v_mercado_actual from anon;
grant select on v_mercado_actual to authenticated;

analyze mercado_ahora;

-- ── 4) Comprobación ────────────────────────────────────────────────────────
-- 'monedas' debe ser 11 y 'hace_minutos' un número chico (lo que lleve la última
-- corrida del robot). 'historial' es lo que sigue guardado, intacto.
select (select count(*) from mercado_ahora)                                   as monedas,
       (select round(extract(epoch from (now() - max(fecha)))/60)
          from mercado_ahora)                                                 as hace_minutos,
       (select count(*) from precios_mercado)                                 as historial,
       pg_size_pretty(pg_total_relation_size('precios_mercado'))              as peso_historial;
