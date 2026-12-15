-- Busca cierres de caja de los ultimos 60 dias cuyo total del DIA no coincide con la suma de sus TURNOS
-- (o cuya hora de cierre quedó antes de la apertura). Solo lee, no cambia nada.
-- Cada fecha que salga se puede arreglar con corregir_cierre_dia.sql
\pset pager off
\pset null '-'
select c.fecha,
       to_char(c.abierta_at at time zone 'America/Santiago','HH24:MI') abrio,
       to_char(c.cerrada_at at time zone 'America/Santiago','HH24:MI') cerro,
       case when c.cerrada_at < c.abierta_at then 'HORA DE CIERRE ANTES DE ABRIR' else '' end aviso,
       c.ventas_cantidad dia_n, coalesce(sum(t.ventas_cantidad),0)::int turnos_n,
       c.ventas_efectivo::bigint dia_efectivo, coalesce(sum(t.ventas_efectivo),0)::bigint turnos_efectivo,
       c.ventas_transferencia::bigint dia_transf, coalesce(sum(t.ventas_transferencia),0)::bigint turnos_transf,
       c.ventas_tarjeta::bigint dia_tarjeta, coalesce(sum(t.ventas_tarjeta),0)::bigint turnos_tarjeta,
       c.diferencia::bigint dif_guardada
  from cierres_caja c left join turnos_caja t on t.cierre_id = c.id and t.estado = 'cerrado'
 where c.estado = 'cerrada' and c.fecha >= current_date - 60
 group by c.id
having c.cerrada_at < c.abierta_at
    or coalesce(c.ventas_cantidad,0) <> coalesce(sum(t.ventas_cantidad),0)
    or round(coalesce(c.ventas_efectivo,0)) <> round(coalesce(sum(t.ventas_efectivo),0))
    or round(coalesce(c.ventas_transferencia,0)) <> round(coalesce(sum(t.ventas_transferencia),0))
    or round(coalesce(c.ventas_tarjeta,0)) <> round(coalesce(sum(t.ventas_tarjeta),0))
 order by c.fecha desc;
