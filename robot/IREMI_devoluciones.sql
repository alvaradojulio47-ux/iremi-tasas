-- ===== IREMI · ¿Se devolvió esa plata? =====
--
-- NO ESCRIBE NADA. Solo muestra.
--
-- Para qué sirve:
--   Quedan 4 depósitos que no calzan con ningún cambio:
--       4247  $414.000  BARRIOS  (04/11)
--       4353  $10.000   BARRIOS  (17/11)
--       4338  $10.000   CHIRINOS (16/11)
--       4411  $38.760   VELIZ    (27/11)
--
--   BARRIOS, CHIRINOS y VELIZ son revendedores: cada depósito que hacen paga UN
--   cambio, el mismo día o al día siguiente. Esos 4 no siguen ese patrón.
--   La explicación más probable es que esa plata haya salido de vuelta: un
--   depósito por error, o un cambio que se cayó y se devolvió.
--
--   Esta consulta muestra TODO el movimiento de esas tres personas — lo que
--   entró y lo que salió — para ver si hay una salida que calce.
--
-- Cómo leerla:
--   'entro'  = plata que te llegó (abono).
--   'salio'  = plata que les devolviste (cargo).
--   Si aparece un 'salio' de $414.000 cerca del 04/11, el caso está cerrado:
--   ese depósito no es un cambio, es un ida y vuelta.
--
--   Abajo de todo va una fila 'TOTAL' por persona: si entró y salió lo mismo,
--   no falta nada.

select coalesce(
         case when descripcion ilike '%BARRIOS%'  then 'BARRIOS'
              when descripcion ilike '%CHIRINOS%' then 'CHIRINOS'
              when descripcion ilike '%VELIZ%'    then 'VELIZ'
         end, '?')                                  as persona,
       fecha,
       left(descripcion, 40)                        as descripcion,
       abono                                        as entro,
       cargo                                        as salio,
       categoria,
       case when orden_binance is null then '—' else 'unido' end as estado,
       id                                           as banco_id
  from banco_movimientos
 where (   descripcion ilike '%BARRIOS%'
        or descripcion ilike '%CHIRINOS%'
        or descripcion ilike '%VELIZ%')
   and fecha >= '2026-10-01'

union all

select case when descripcion ilike '%BARRIOS%'  then 'BARRIOS'
            when descripcion ilike '%CHIRINOS%' then 'CHIRINOS'
            else 'VELIZ' end                        as persona,
       null, '>>> TOTAL DESDE EL 01/10',
       sum(abono), sum(cargo), null, null, null
  from banco_movimientos
 where (   descripcion ilike '%BARRIOS%'
        or descripcion ilike '%CHIRINOS%'
        or descripcion ilike '%VELIZ%')
   and fecha >= '2026-10-01'
 group by 1

 order by 1, 2 nulls last;
