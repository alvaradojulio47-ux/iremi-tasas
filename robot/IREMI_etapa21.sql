-- ===== APP IREMI · ETAPA 21: un día sin tasa deja de ser un agujero permanente =====
--
-- El problema (encontrado el 03-dic-2026):
--   El lunes 16 de noviembre no se guardó la tasa del día. Las 10 ventas de ese día
--   quedaron con metodo_clp = 'sin_tasa' y sin valor en pesos. El libro contó
--   ~$549.000 de menos, y el cuadre mostró eso como un "sobrante" del banco de
--   $545.307 que en realidad nunca existió: no entró plata de más, faltó registrar
--   ventas.
--
-- Por qué no se arregló solo:
--   La etapa 17 dejó dos mecanismos. El primero rellena las ventas pendientes, pero
--   corre UNA sola vez, cuando se instala. El segundo se dispara al guardar la tasa
--   del día y completa las ventas DE ESE DÍA. Si la tasa de un día nunca se guarda,
--   ese segundo mecanismo nunca se activa para ese día, y las ventas quedan en cero
--   para siempre. Nadie vuelve a intentarlo.
--
-- La solución: una función que se puede llamar cuantas veces se quiera, que busca
-- ventas sin valorizar de cualquier día y las completa con la última tasa conocida
-- (hasta 7 días antes), dejándolas marcadas como 'tasa_anterior' para que se vea que
-- son estimadas y no exactas.
--
-- No inventa datos: usa tus propias tasas publicadas. No toca las ventas que ya
-- tienen valor ni las que tienen monto puesto a mano.
-- Se puede correr más de una vez. Va después de la etapa 17.

-- ── 1) La función ──────────────────────────────────────────────────────────
create or replace function completar_ventas_sin_tasa()
returns table(valorizadas int, quedan_pendientes int)
language plpgsql
security definer
set search_path = public
as $$
declare n int;
begin
  with faltan as (
    select o.order_number, o.monto_fiat, o.fiat,
           (o.creado at time zone 'America/Santiago')::date as dia
      from robot_ordenes o
     where o.tipo = 'SELL' and o.estado = 'COMPLETED'
       and o.clp is null and o.clp_manual is null
       and o.monto_fiat is not null and o.fiat <> 'CLP'),
  calc as (
    select f.*, t.valor, t.dia_tasa
      from faltan f cross join lateral tasa_para(f.fiat, f.dia) t)
  update robot_ordenes o
     set clp        = round(c.monto_fiat / c.valor),
         tasa_usada = c.valor,
         metodo_clp = case when c.dia_tasa = c.dia then 'base' else 'tasa_anterior' end
    from calc c
   where c.order_number = o.order_number;

  get diagnostics n = row_count;

  return query
    select n,
           (select count(*)::int from robot_ordenes o
             where o.tipo = 'SELL' and o.estado = 'COMPLETED'
               and o.clp is null and o.clp_manual is null
               and o.monto_fiat is not null and o.fiat <> 'CLP');
end $$;

revoke all on function completar_ventas_sin_tasa() from public, anon;
grant execute on function completar_ventas_sin_tasa() to authenticated;

-- ── 2) Qué días quedaron sin tasa teniendo ventas ─────────────────────────
-- Para que el agujero sea visible, no haya que descubrirlo por casualidad.
create or replace view v_dias_sin_tasa with (security_invoker = true) as
select d.dia,
       count(*)                                        as ventas,
       count(*) filter (where o.metodo_clp = 'tasa_anterior') as valorizadas_con_tasa_anterior,
       count(*) filter (where o.clp is null)            as aun_sin_valor
  from (select (creado at time zone 'America/Santiago')::date as dia, *
          from robot_ordenes
         where tipo = 'SELL' and estado = 'COMPLETED' and fiat <> 'CLP') o
  join lateral (select o.dia) d on true
 where not exists (select 1 from tasas_diarias t where t.fecha = d.dia)
 group by d.dia
 order by d.dia desc;

revoke all on v_dias_sin_tasa from anon;
grant select on v_dias_sin_tasa to authenticated;

-- ── 3) Que se reintente solo ───────────────────────────────────────────────
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'completar_ventas_sin_tasa';
    perform cron.schedule('completar_ventas_sin_tasa', '20 * * * *',
                          'select completar_ventas_sin_tasa()');
    raise notice 'pg_cron activo: se reintenta cada hora';
  else
    raise notice 'pg_cron no está activo. La app llama a esta función al abrir Inicio, '
                 'así que igual se reintenta; si quieres que ocurra sin abrir la app, '
                 'activa pg_cron en Database → Extensions y vuelve a correr esta etapa.';
  end if;
exception when others then
  raise notice 'No pude programar el reintento automático (%). La app igual la llama.', sqlerrm;
end $$;

-- ── 4) Correrla ahora y mostrar el resultado ──────────────────────────────
select * from completar_ventas_sin_tasa();
