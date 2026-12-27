-- "Gioca" (Supabase): entra nella partita aperta migliore oppure ne apre una nuova. Eseguire dopo supabase_accounts.sql.
-- Le partite aperte sono stanze normali con info.public = true; info.n è il numero di giocatori dichiarato da chi ospita.
alter table mv.rooms add column if not exists fails int not null default 0;

create or replace function public.mv_play(p_peer text, p_name text, p_version text, p_addr jsonb, p_info jsonb, p_skip text[], p_new boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare r mv.rooms; v_code text; v_skip text[] := coalesce(p_skip[1:8], '{}');
begin
  if p_peer is null or p_peer !~ '^[0-9a-f]{32}$' or length(coalesce(p_name, '')) > 24 or length(coalesce(p_version, '')) > 24
     or jsonb_typeof(p_addr) is distinct from 'object' or length(p_addr::text) > 1500
     or jsonb_typeof(p_info) is distinct from 'object' or length(p_info::text) > 800 then
    return jsonb_build_object('ok', false, 'error', 'ERR_INPUT');
  end if;
  if not mv.hit('play:' || mv.ip(), 60, interval '1 minute') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  -- Uno alla volta: chi preme "Gioca" nello stesso istante finisce nella stessa partita.
  perform pg_advisory_xact_lock(24560);
  delete from mv.rooms where beat < now() - interval '12 seconds';
  if cardinality(v_skip) > 0 then update mv.rooms set fails = fails + 1 where code = v_skip[cardinality(v_skip)]; end if;
  if p_new is not true then
    -- n: chi sta giocando, secondo chi ospita. coming: chi sta entrando e non è ancora contato.
    select q.* into r from mv.rooms q cross join lateral (select
        case when q.info ->> 'n' ~ '^[0-9]{1,2}$' then greatest((q.info ->> 'n')::int, 1) else 1 end as n,
        case when q.info ->> 'max' ~ '^[0-9]{1,2}$' then least((q.info ->> 'max')::int, 16) else 8 end as seats,
        (select count(*) from mv.guests g where g.code = q.code and g.seen > now() - interval '6 seconds') as coming) c
      where q.info ->> 'public' = 'true' and q.version = p_version and q.host_token <> p_peer and q.code <> all (v_skip)
        and c.n + c.coming < c.seats and (q.fails < 3 or c.n > 1)
        -- Due reti che cambiano porta a ogni destinazione (dati mobili) si raggiungono solo per altre strade: inutile proporle.
        and not (coalesce(p_addr ->> 'sym', '') = 'true' and coalesce(q.addr ->> 'sym', '') = 'true'
          and split_part(coalesce(q.addr ->> 'pub', ''), ':', 1) <> split_part(coalesce(p_addr ->> 'pub', ''), ':', 1) and coalesce(q.addr ->> 'upnp', '') = ''
          and (coalesce(q.addr ->> 'v6', '') = '' or coalesce(p_addr ->> 'v6', '') = '') and (coalesce(q.addr ->> 'relay', '') = '' or coalesce(p_addr ->> 'relay', '') = ''))
      order by least(c.n, 2) desc, q.fails, q.created limit 1;
    if r.code is not null then
      insert into mv.guests (code, peer, addr) values (r.code, p_peer, p_addr) on conflict (code, peer) do update set addr = excluded.addr, seen = now();
      return jsonb_build_object('ok', true, 'role', 'guest', 'code', r.code, 'host', jsonb_build_object('name', r.host_name, 'info', r.info,
        -- Gli indirizzi della rete di casa servono solo a chi è nella stessa casa (o quando non si sa).
        'addr', case when coalesce(r.addr ->> 'pub', '') <> '' and coalesce(p_addr ->> 'pub', '') <> ''
          and split_part(r.addr ->> 'pub', ':', 1) <> split_part(p_addr ->> 'pub', ':', 1) then r.addr - 'lan' else r.addr end));
    end if;
  end if;
  if (select count(*) from mv.rooms) > 1000 then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  loop
    v_code := mv.random_code(8);
    insert into mv.rooms (code, host_token, host_name, version, addr, info)
      values (v_code, p_peer, coalesce(p_name, ''), coalesce(p_version, ''), p_addr, p_info || '{"public": true}') on conflict (code) do nothing;
    exit when found;
  end loop;
  return jsonb_build_object('ok', true, 'role', 'host', 'code', v_code);
end $fn$;

-- Indirizzo del punto di appoggio (cartella relay/): vuoto finché non è in funzione. Il gioco lo chiede all'avvio.
create table if not exists mv.config (key text primary key, value text not null);
alter table mv.config enable row level security;
create or replace function public.mv_net() returns jsonb language sql stable security definer set search_path = '' as $fn$
  select jsonb_build_object('ok', true, 'relay', coalesce((select c.value from mv.config c where c.key = 'relay'), ''));
$fn$;
revoke all on function public.mv_net() from public, anon, authenticated;
grant execute on function public.mv_net() to anon;

revoke all on function public.mv_play(text, text, text, jsonb, jsonb, text[], boolean) from public, anon, authenticated;
grant execute on function public.mv_play(text, text, text, jsonb, jsonb, text[], boolean) to anon;
notify pgrst, 'reload schema';
