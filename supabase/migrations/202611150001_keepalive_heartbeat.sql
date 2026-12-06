-- Keep-alive del plan free de Supabase.
--
-- Supabase pausa los proyectos free que no reciben "sufficient user database
-- activity" en 7 dias. Las lecturas anonimas no alcanzaron (pausas del 29/05,
-- 05/06, 13/07 y 11/2026). Esta funcion genera una ESCRITURA real en la base,
-- llamable con la anon key, sin login y sin tocar datos de ningun usuario:
--
--   * keepalive_heartbeat tiene una sola fila (id = 1) y no tiene user_id: no
--     aparece en ninguna pantalla, informe ni historial.
--   * La tabla tiene RLS sin politicas y sin grants: ni la app ni la API la
--     pueden leer o escribir directo. Solo la toca keepalive_ping().
--   * keepalive_ping() actualiza como mucho una vez por minuto, asi que
--     llamarla de mas no genera carga.
--
-- Idempotente: se puede correr mas de una vez.

create table if not exists public.keepalive_heartbeat (
  id smallint primary key default 1 check (id = 1),
  last_ping_at timestamptz not null default now(),
  ping_count bigint not null default 0
);

alter table public.keepalive_heartbeat enable row level security;
revoke all on table public.keepalive_heartbeat from anon, authenticated;

insert into public.keepalive_heartbeat (id)
values (1)
on conflict (id) do nothing;

create or replace function public.keepalive_ping()
returns timestamptz
language plpgsql
security definer
set search_path = public
as $$
declare
  pinged_at timestamptz;
begin
  update public.keepalive_heartbeat
  set last_ping_at = now(),
      ping_count = ping_count + 1
  where id = 1
    and last_ping_at < now() - interval '1 minute';

  select last_ping_at into pinged_at
  from public.keepalive_heartbeat
  where id = 1;

  return pinged_at;
end;
$$;

revoke all on function public.keepalive_ping() from public;
grant execute on function public.keepalive_ping() to anon, authenticated;
