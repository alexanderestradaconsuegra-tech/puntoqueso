-- Compara, para los últimos 60 días, lo guardado en cada cierre del día con lo que salen sumando las ventas reales
-- (las de sus turnos + las hechas con la caja abierta). Solo lee, no cambia nada.
-- Muestra solo los días que NO coinciden. Cada fecha se arregla con corregir_cierre_dia.sql
\pset pager off
\pset null '-'
drop table if exists pg_temp._n;
create temp table _n as
with c as (select * from cierres_caja where estado = 'cerrada' and fecha >= current_date - 60),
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
select c.fecha, to_char(c.abierta_at at time zone 'America/Santiago','HH24:MI') abrio, to_char(c.cerrada_at at time zone 'America/Santiago','HH24:MI') cerro,
       case when c.cerrada_at < c.abierta_at then 'CIERRE ANTES DE ABRIR' else '' end aviso,
       c.ventas_cantidad n_guardado, n.n n_real,
       c.ventas_efectivo::bigint ef_guardado, n.ef::bigint ef_real,
       c.ventas_transferencia::bigint tr_guardado, n.tr::bigint tr_real,
       c.ventas_tarjeta::bigint ta_guardado, n.ta::bigint ta_real,
       c.diferencia::bigint dif_guardada,
       (c.total_contado - (c.fondo_inicial + n.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0)))::bigint dif_real
  from cierres_caja c join _n n on n.cierre_id = c.id
 where coalesce(c.ventas_cantidad,0) <> n.n
    or round(coalesce(c.ventas_efectivo,0)) <> round(n.ef)
    or round(coalesce(c.ventas_transferencia,0)) <> round(n.tr)
    or round(coalesce(c.ventas_tarjeta,0)) <> round(n.ta)
 order by c.fecha desc;
