-- CORREGIR EL CIERRE DE UN DIA cuyo reporte quedó con ventas faltantes (la hora de cierre quedó mal y el
-- cierre del día no sumó ventas que SÍ están en los turnos).
-- Rehace los totales del cierre del día sumando sus turnos. NO toca ventas, stock ni lo contado.
-- Uso (primero solo MUESTRA lo que cambiaría):
--   ... psql ... -v fecha=2026-12-08 -f corregir_cierre_dia.sql
-- Para aplicar el cambio:
--   ... psql ... -v fecha=2026-12-08 -v aplicar=1 -f corregir_cierre_dia.sql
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

\echo
\echo '=== ANTES (lo guardado) vs DESPUES (suma de los turnos) ==='
with c as (select * from cierres_caja where fecha = :'fecha'::date and estado = 'cerrada'),
t as (
  select c.id,
         coalesce(sum(tc.ventas_cantidad),0)::int n, coalesce(sum(tc.ventas_efectivo),0) ef, coalesce(sum(tc.ventas_transferencia),0) tr,
         coalesce(sum(tc.ventas_tarjeta),0) ta, coalesce(sum(tc.ventas_mercadopago),0) mp
    from c join turnos_caja tc on tc.cierre_id = c.id and tc.estado = 'cerrado' group by c.id)
select c.fecha, c.ventas_cantidad n_antes, t.n n_despues,
       c.ventas_efectivo::bigint ef_antes, t.ef::bigint ef_despues,
       c.ventas_transferencia::bigint tr_antes, t.tr::bigint tr_despues,
       c.ventas_tarjeta::bigint ta_antes, t.ta::bigint ta_despues,
       c.total_esperado::bigint esperado_antes,
       (c.fondo_inicial + t.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0))::bigint esperado_despues,
       c.total_contado::bigint contado,
       (c.total_contado - (c.fondo_inicial + t.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0)))::bigint diferencia_despues
  from c join t on t.id = c.id;

\if :aplicar
  \echo
  \echo '=== APLICANDO ==='
  update cierres_caja c set
         ventas_cantidad = t.n, ventas_efectivo = t.ef, ventas_transferencia = t.tr, ventas_tarjeta = t.ta, ventas_mercadopago = t.mp,
         total_esperado = c.fondo_inicial + t.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0),
         diferencia = c.total_contado - (c.fondo_inicial + t.ef + coalesce(c.ingresos,0) - coalesce(c.retiros,0)),
         notas = trim(both ' ' from coalesce(c.notas,'') || ' [Totales corregidos desde los turnos: la hora de cierre estaba mal]')
    from (select tc.cierre_id,
                 coalesce(sum(tc.ventas_cantidad),0)::int n, coalesce(sum(tc.ventas_efectivo),0) ef, coalesce(sum(tc.ventas_transferencia),0) tr,
                 coalesce(sum(tc.ventas_tarjeta),0) ta, coalesce(sum(tc.ventas_mercadopago),0) mp
            from turnos_caja tc where tc.estado = 'cerrado' group by tc.cierre_id) t
   where c.id = t.cierre_id and c.fecha = :'fecha'::date and c.estado = 'cerrada';
  select fecha, ventas_cantidad n, ventas_efectivo::bigint ef, ventas_transferencia::bigint tr, ventas_tarjeta::bigint ta,
         total_esperado::bigint esperado, total_contado::bigint contado, diferencia::bigint dif from cierres_caja where fecha = :'fecha'::date;
\else
  \echo
  \echo '(Solo se mostró. Para aplicar el cambio agrega:  -v aplicar=1 )'
\endif
