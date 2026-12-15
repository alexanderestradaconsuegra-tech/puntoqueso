-- CORREGIR EL CIERRE DE UN DIA cuyo reporte quedó con ventas mal sumadas (hora de cierre mala por reloj del equipo,
-- o ventas sin turno). Rehace los totales del cierre desde las ventas reales del día: las de sus turnos más las
-- hechas con la caja abierta. NO toca ventas, stock ni lo contado. Recalcula esperado y diferencia.
-- Uso (primero solo MUESTRA lo que cambiaría):
--   ... psql ... -v fecha=2026-12-07 -f corregir_cierre_dia.sql
-- Para aplicar el cambio:
--   ... psql ... -v fecha=2026-12-07 -v aplicar=1 -f corregir_cierre_dia.sql
\set ON_ERROR_STOP on
\pset pager off
\pset null '-'
\if :{?aplicar}
\else
  \set aplicar 0
\endif

\echo
\echo '=== HORA REAL DEL CIERRE segun el registro de auditoria (hora del servidor, no del celular) ==='
select to_char(created_at at time zone 'America/Santiago','DD-MM HH24:MI') cuando, usuario, accion, left(detalle,90) detalle
  from auditlog
 where (created_at at time zone 'America/Santiago')::date between :'fecha'::date and (:'fecha'::date + 1)
   and (accion ilike '%caja%' or accion ilike '%turno%')
 order by created_at;

drop table if exists pg_temp._n;
create temp table _n as
with c as (select * from cierres_caja where estado = 'cerrada' and fecha = :'fecha'::date),
v as (
  select c.id cierre_id, ve.id,
         case when ve.monto_transferencia is not null then coalesce(ve.monto_efectivo,0)
              when ve.metodo_pago = 'mixto' then coalesce(ve.monto_efectivo,0)
              when ve.metodo_pago in ('transferencia','tarjeta','mercadopago') then 0 else ve.total end ef,
         case when ve.monto_transferencia is not null then ve.monto_transferencia
              when ve.metodo_pago = 'mixto' then coalesce(ve.monto_otro,0)
              when ve.metodo_pago = 'transferencia' then ve.total else 0 end tr,
         case when ve.monto_transferencia is not null then coalesce(ve.monto_tarjeta,0)
              when ve.metodo_pago = 'tarjeta' then ve.total else 0 end ta,
         case when ve.monto_transferencia is not null then coalesce(ve.monto_mercadopago,0)
              when ve.metodo_pago = 'mercadopago' then ve.total else 0 end mp
    from c join ventas ve on not ve.anulada and not coalesce(ve.fuera_caja,false) and ve.estado_pago is distinct from 'pendiente'
     and (ve.created_at at time zone 'America/Santiago')::date = c.fecha
     and ( ve.turno_id in (select id from turnos_caja where cierre_id = c.id)
        or (ve.created_at >= c.abierta_at and ve.created_at <= c.cerrada_at) ))
select c.id cierre_id, count(v.id)::int n, coalesce(sum(v.ef),0) ef, coalesce(sum(v.tr),0) tr, coalesce(sum(v.ta),0) ta, coalesce(sum(v.mp),0) mp
  from c left join v on v.cierre_id = c.id group by c.id;

\echo
\echo '=== ANTES (lo guardado) vs DESPUES (recalculado desde las ventas) ==='
select c.fecha, c.ventas_cantidad n_antes, n.n n_despues,
       c.ventas_efectivo::bigint ef_antes, n.ef::bigint ef_despues,
       c.ventas_transferencia::bigint tr_antes, n.tr::bigint tr_despues,
       c.ventas_tarjeta::bigint ta_antes, n.ta::bigint ta_despues,
       c.total_esperado::bigint esperado_antes, (c.fondo_inicial + n.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0))::bigint esperado_despues,
       c.total_contado::bigint contado, c.diferencia::bigint dif_antes,
       (c.total_contado - (c.fondo_inicial + n.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0)))::bigint dif_despues
  from cierres_caja c join _n n on n.cierre_id = c.id;

\if :aplicar
  \echo
  \echo '=== APLICANDO ==='
  update cierres_caja c set
         ventas_cantidad = n.n, ventas_efectivo = n.ef, ventas_transferencia = n.tr, ventas_tarjeta = n.ta, ventas_mercadopago = n.mp,
         total_esperado = c.fondo_inicial + n.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0),
         diferencia = c.total_contado - (c.fondo_inicial + n.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0)),
         notas = trim(both ' ' from coalesce(c.notas,'') || ' [Totales corregidos desde las ventas del día]')
    from _n n where c.id = n.cierre_id;
  select fecha, ventas_cantidad n, ventas_efectivo::bigint ef, ventas_transferencia::bigint tr, ventas_tarjeta::bigint ta,
         total_esperado::bigint esperado, total_contado::bigint contado, diferencia::bigint dif from cierres_caja where fecha = :'fecha'::date;
\else
  \echo
  \echo '(Solo se mostró. Para aplicar el cambio agrega:  -v aplicar=1 )'
\endif
