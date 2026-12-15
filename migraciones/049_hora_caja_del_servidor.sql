-- ═════════════════════════════════════════════════════════════════
--  049 — Las horas de apertura y cierre de caja y de turno las pone el SERVIDOR
--
--  Antes la hora la mandaba el celular/computador de quien abría o cerraba. Si ese
--  equipo tenía el reloj mal (pasó el 08-12: se guardó cierre 09:35 y era 15:07), el
--  reporte del día dejaba afuera las ventas. Ahora, al abrir o cerrar una caja o un
--  turno, el servidor escribe su propia hora, sin importar lo que mande el equipo.
--  No cambia filas existentes. Idempotente.
-- ═════════════════════════════════════════════════════════════════
begin;

create or replace function public.hora_servidor_cierres_caja() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.estado = 'abierta' then new.abierta_at := now(); end if;
  else
    if new.estado = 'abierta' and old.abierta_at is null and new.abierta_at is not null then new.abierta_at := now(); end if;
    if old.estado = 'abierta' and new.estado = 'cerrada' then new.cerrada_at := now(); end if;
  end if;
  return new;
end $$;

create or replace function public.hora_servidor_turnos_caja() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.estado = 'abierto' then new.inicio_at := now(); end if;
  else
    if old.estado = 'abierto' and new.estado = 'cerrado' then new.fin_at := now(); end if;
  end if;
  return new;
end $$;

drop trigger if exists trg_hora_servidor_cierres on public.cierres_caja;
create trigger trg_hora_servidor_cierres before insert or update on public.cierres_caja
  for each row execute function public.hora_servidor_cierres_caja();

drop trigger if exists trg_hora_servidor_turnos on public.turnos_caja;
create trigger trg_hora_servidor_turnos before insert or update on public.turnos_caja
  for each row execute function public.hora_servidor_turnos_caja();

notify pgrst, 'reload schema';
commit;
