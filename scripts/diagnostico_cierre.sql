-- DIAGNOSTICO DE UN CIERRE DE CAJA (solo lee, no cambia nada).
-- Uso: ... psql ... -v fecha=2026-12-14 -f diagnostico_cierre.sql
-- Explica, venta por venta, si entró o no al cierre del día y por qué.
\set ON_ERROR_STOP on
\pset pager off
\pset null '-'

\echo
\echo '=== 1. CIERRE GUARDADO DEL DIA (lo que el sistema calculó al cerrar) ==='
select fecha, estado, to_char(abierta_at at time zone 'America/Santiago','HH24:MI') abrio, to_char(cerrada_at at time zone 'America/Santiago','HH24:MI') cerro,
       fondo_inicial::bigint fondo, ventas_cantidad n, ventas_efectivo::bigint efectivo, ventas_transferencia::bigint transf,
       ventas_tarjeta::bigint tarjeta, ventas_mercadopago::bigint mp, total_esperado::bigint esperado, total_contado::bigint contado, diferencia::bigint dif
  from cierres_caja where fecha = :'fecha'::date;

\echo
\echo '=== 2. TURNOS DEL DIA ==='
select t.numero, t.cajero, t.estado, to_char(t.inicio_at at time zone 'America/Santiago','HH24:MI') inicio, to_char(t.fin_at at time zone 'America/Santiago','HH24:MI') fin,
       t.ventas_cantidad n, t.ventas_efectivo::bigint efectivo, t.ventas_transferencia::bigint transf, t.ventas_tarjeta::bigint tarjeta, t.ventas_mercadopago::bigint mp, t.total_vendido::bigint vendido
  from turnos_caja t join cierres_caja c on c.id = t.cierre_id where c.fecha = :'fecha'::date order by t.numero;

\echo
\echo '=== 3. TODAS LAS VENTAS DEL DIA Y SI ENTRARON AL CIERRE (columna "entra") ==='
select to_char(v.created_at at time zone 'America/Santiago','HH24:MI') hora, coalesce(v.boleta_numero, v.id) boleta, v.registrado_por vendedor,
       v.metodo_pago medio, v.total::bigint total, v.estado_pago pago, v.turno_id turno, v.fuera_caja fuera,
       case when v.anulada then 'NO: anulada'
            when v.fuera_caja then 'NO: fuera de caja (venta del dueño)'
            when v.estado_pago = 'pendiente' then 'NO: pendiente de pago'
            when c.abierta_at is not null and v.created_at < c.abierta_at then 'NO: antes de abrir la caja'
            when c.cerrada_at is not null and v.created_at > c.cerrada_at then 'NO: despues de cerrar la caja'
            when v.turno_id is null then 'SI en el dia / NO en ningun turno (sin turno)'
            else 'SI' end entra
  from ventas v left join cierres_caja c on c.fecha = :'fecha'::date
 where (v.created_at at time zone 'America/Santiago')::date = :'fecha'::date
 order by v.created_at;

\echo
\echo '=== 4. RESUMEN: monto por motivo y medio de pago (lo que NO entró al cierre es lo que falta en el reporte) ==='
select case when v.anulada then 'anulada'
            when v.fuera_caja then 'fuera de caja (dueño)'
            when v.estado_pago = 'pendiente' then 'pendiente de pago'
            when c.abierta_at is not null and v.created_at < c.abierta_at then 'antes de abrir caja'
            when c.cerrada_at is not null and v.created_at > c.cerrada_at then 'despues de cerrar caja'
            else 'entra al cierre' end motivo,
       count(*) ventas, sum(v.total)::bigint total,
       sum(coalesce(v.monto_efectivo,0))::bigint efectivo, sum(coalesce(v.monto_transferencia,0))::bigint transf,
       sum(coalesce(v.monto_tarjeta,0))::bigint tarjeta, sum(coalesce(v.monto_mercadopago,0))::bigint mp
  from ventas v left join cierres_caja c on c.fecha = :'fecha'::date
 where (v.created_at at time zone 'America/Santiago')::date = :'fecha'::date
 group by 1 order by 1;

\echo
\echo '=== 5. VENTAS HECHAS CON OTRA FECHA (venta de dia pasado registrada este dia: no entran a la caja de hoy) ==='
select to_char(v.created_at at time zone 'America/Santiago','DD-MM HH24:MI') fecha_venta, coalesce(v.boleta_numero, v.id) boleta, v.total::bigint total, v.metodo_pago medio,
       to_char(a.created_at at time zone 'America/Santiago','DD-MM HH24:MI') registrada_el, a.usuario
  from auditlog a join ventas v on v.boleta_numero::text = substring(a.detalle from 'Boleta ([0-9]+)')
 where a.accion = 'Venta registrada' and a.detalle ilike '%con fecha%'
   and (a.created_at at time zone 'America/Santiago')::date = :'fecha'::date
 order by a.created_at;
