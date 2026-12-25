-- Stanze per le partite tra amici (Supabase). Le tabelle stanno in uno schema privato non esposto:
-- la chiave pubblica del gioco può solo chiamare le tre funzioni qui sotto.
create schema if not exists mv;
revoke all on schema mv from public, anon, authenticated;

create table if not exists mv.rooms (
  code text primary key, host_token text not null, host_name text not null, version text not null,
  addr jsonb not null, info jsonb not null, beat timestamptz not null default now(), created timestamptz not null default now());
create index if not exists rooms_beat on mv.rooms (beat);
create table if not exists mv.guests (
  code text not null references mv.rooms (code) on delete cascade, peer text not null, addr jsonb not null,
  seen timestamptz not null default now(), primary key (code, peer));
alter table mv.rooms enable row level security;
alter table mv.guests enable row level security;

-- Entra in una stanza: il primo diventa host, gli altri ricevono l'indirizzo dell'host.
create or replace function public.mv_room_enter(p_code text, p_peer text, p_name text, p_version text, p_addr jsonb, p_info jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare r mv.rooms;
begin
  if p_code is null or p_code !~ '^[A-Z0-9]{4,12}$' or p_peer is null or p_peer !~ '^[0-9a-f]{32}$'
     or length(coalesce(p_name, '')) > 24 or length(coalesce(p_version, '')) > 24
     or jsonb_typeof(p_addr) is distinct from 'object' or length(p_addr::text) > 1500
     or jsonb_typeof(p_info) is distinct from 'object' or length(p_info::text) > 800 then
    return jsonb_build_object('ok', false, 'error', 'ERR_INPUT');
  end if;
  delete from mv.rooms where beat < now() - interval '12 seconds';
  if (select count(*) from mv.rooms) > 1000 then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  insert into mv.rooms (code, host_token, host_name, version, addr, info)
    values (p_code, p_peer, coalesce(p_name, ''), coalesce(p_version, ''), p_addr, p_info) on conflict (code) do nothing;
  select * into r from mv.rooms where code = p_code;
  if r.code is null then return jsonb_build_object('ok', false, 'error', 'ERR_ROOM_LOST'); end if;
  if r.host_token = p_peer then return jsonb_build_object('ok', true, 'role', 'host'); end if;
  if r.version <> p_version then return jsonb_build_object('ok', false, 'error', 'ERR_VERSION'); end if;
  delete from mv.guests where code = p_code and seen < now() - interval '40 seconds';
  if (select count(*) from mv.guests where code = p_code) > 24 then return jsonb_build_object('ok', false, 'error', 'ERR_FULL'); end if;
  insert into mv.guests (code, peer, addr) values (p_code, p_peer, p_addr)
    on conflict (code, peer) do update set addr = excluded.addr, seen = now();
  return jsonb_build_object('ok', true, 'role', 'guest', 'host', jsonb_build_object('name', r.host_name, 'addr', r.addr, 'info', r.info));
end $fn$;

-- Battito dell'host: mantiene viva la stanza e restituisce gli indirizzi di chi sta entrando.
create or replace function public.mv_room_beat(p_code text, p_peer text, p_addr jsonb, p_info jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  if jsonb_typeof(p_addr) is distinct from 'object' or length(p_addr::text) > 1500
     or jsonb_typeof(p_info) is distinct from 'object' or length(p_info::text) > 800 then
    return jsonb_build_object('ok', false, 'error', 'ERR_INPUT');
  end if;
  update mv.rooms set beat = now(), addr = p_addr, info = p_info where code = p_code and host_token = p_peer;
  if not found then return jsonb_build_object('ok', false, 'error', 'ERR_ROOM_LOST'); end if;
  return jsonb_build_object('ok', true, 'guests', coalesce((select jsonb_agg(g.addr) from mv.guests g
    where g.code = p_code and g.seen > now() - interval '20 seconds'), '[]'::jsonb));
end $fn$;

create or replace function public.mv_room_leave(p_code text, p_peer text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  delete from mv.rooms where code = p_code and host_token = p_peer;
  delete from mv.guests where code = p_code and peer = p_peer;
  return jsonb_build_object('ok', true);
end $fn$;

revoke all on function public.mv_room_enter(text, text, text, text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.mv_room_beat(text, text, jsonb, jsonb) from public, anon, authenticated;
revoke all on function public.mv_room_leave(text, text) from public, anon, authenticated;
grant usage on schema public to anon;
grant execute on function public.mv_room_enter(text, text, text, text, jsonb, jsonb) to anon;
grant execute on function public.mv_room_beat(text, text, jsonb, jsonb) to anon;
grant execute on function public.mv_room_leave(text, text) to anon;
notify pgrst, 'reload schema';
