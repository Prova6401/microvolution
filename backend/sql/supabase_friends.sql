-- Amici (Supabase): codice amico, richieste, presenza. Eseguire dopo supabase_accounts.sql.
-- Il codice amico non è segreto: serve solo a farsi trovare. Il codice di recupero della password è un'altra cosa e non sta qui.
-- Un'amicizia vale solo quando l'altro accetta; solo allora si vede se è in partita e lo si può raggiungere.
alter table mv.accounts add column if not exists friend_code text not null default mv.random_code(8);
create unique index if not exists accounts_friend_code on mv.accounts (friend_code);
alter table mv.accounts add column if not exists online timestamptz;
alter table mv.accounts add column if not exists place jsonb not null default '{}';

create table if not exists mv.friends (
  asker uuid not null references mv.accounts (id) on delete cascade, target uuid not null references mv.accounts (id) on delete cascade,
  accepted boolean not null default false, since timestamptz not null default now(), primary key (asker, target), check (asker <> target));
create index if not exists friends_target on mv.friends (target);
alter table mv.friends enable row level security;

create or replace function mv.friend_card(a mv.accounts) returns jsonb language sql stable set search_path = '' as
$fn$ select jsonb_build_object('name', a.username, 'xp', a.xp,
  'avatar', case when a.doc ->> 'avatar' ~ '^[a-z]{1,12}$' then a.doc ->> 'avatar' else 'cell' end) $fn$;

-- Segnala dove sono (p_place: {} nel menu, {room, open, coop, stage} in partita con altri, {solo} da soli) e restituisce codice, amici e richieste.
create or replace function public.mv_friends(p_token text, p_place jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v uuid := mv.session(p_token); me mv.accounts; here jsonb := '{}';
begin
  if v is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  if not mv.hit('friends:' || v::text, 60, interval '1 minute') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  if jsonb_typeof(p_place) = 'object' and p_place ->> 'room' ~ '^[A-Z0-9]{4,12}$' then
    here := jsonb_build_object('room', p_place ->> 'room', 'open', p_place ->> 'open' = 'true', 'coop', p_place ->> 'coop' = 'true',
      'stage', case when p_place ->> 'stage' ~ '^[0-9]$' then (p_place ->> 'stage')::int else 0 end);
  elsif jsonb_typeof(p_place) = 'object' and p_place ->> 'solo' = 'true' then
    here := '{"solo": true}';
  end if;
  update mv.accounts set online = case when p_place is null then null else now() end, place = here where id = v returning * into me;
  return jsonb_build_object('ok', true, 'code', me.friend_code,
    'friends', coalesce((select jsonb_agg(mv.friend_card(a) || jsonb_build_object('on', coalesce(a.online > now() - interval '75 seconds', false),
        'place', case when a.online > now() - interval '75 seconds' then a.place else '{}' end) order by a.username_key)
      from mv.friends f join mv.accounts a on a.id = case when f.asker = v then f.target else f.asker end
      where f.accepted and v in (f.asker, f.target)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(mv.friend_card(a) order by f.since) from mv.friends f join mv.accounts a on a.id = f.asker where f.target = v and not f.accepted), '[]'::jsonb),
    'outgoing', coalesce((select jsonb_agg(mv.friend_card(a) order by f.since) from mv.friends f join mv.accounts a on a.id = f.target where f.asker = v and not f.accepted), '[]'::jsonb));
end $fn$;

-- Chiede l'amicizia a chi ha questo codice. Se l'altro l'aveva già chiesta a noi, si diventa amici subito.
create or replace function public.mv_friend_add(p_token text, p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v uuid := mv.session(p_token); other mv.accounts; c text := upper(regexp_replace(left(coalesce(p_code, ''), 40), '[^A-Za-z0-9]', '', 'g'));
begin
  if v is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  -- Pochi tentativi: i codici non si possono indovinare provandoli.
  if not mv.hit('friend:' || v::text, 20, interval '10 minutes') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  select * into other from mv.accounts where friend_code = c;
  if other.id is null then return jsonb_build_object('ok', false, 'error', 'ERR_FRIEND_CODE'); end if;
  if other.id = v then return jsonb_build_object('ok', false, 'error', 'ERR_SELF'); end if;
  perform pg_advisory_xact_lock(24561);
  if exists (select 1 from mv.friends where accepted and ((asker = v and target = other.id) or (asker = other.id and target = v))) then
    return jsonb_build_object('ok', false, 'error', 'ERR_ALREADY_FRIENDS'); end if;
  if (select count(*) from mv.friends where v in (asker, target)) >= 200 or (select count(*) from mv.friends where target = other.id and not accepted) >= 50
     or (select count(*) from mv.friends where other.id in (asker, target)) >= 250 then
    return jsonb_build_object('ok', false, 'error', 'ERR_FRIENDS_FULL'); end if;
  update mv.friends set accepted = true, since = now() where asker = other.id and target = v;
  if found then return jsonb_build_object('ok', true, 'friends', true, 'name', other.username); end if;
  insert into mv.friends (asker, target) values (v, other.id) on conflict do nothing;
  return jsonb_build_object('ok', true, 'friends', false, 'name', other.username);
end $fn$;

-- p_yes: accetta la richiesta ricevuta da questo nome. Altrimenti toglie ogni legame: rifiuta, annulla o rimuove.
create or replace function public.mv_friend_set(p_token text, p_name text, p_yes boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v uuid := mv.session(p_token); o uuid;
begin
  if v is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  if not mv.hit('friendset:' || v::text, 60, interval '10 minutes') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  select id into o from mv.accounts where username_key = lower(btrim(coalesce(p_name, '')));
  if p_yes is true then
    update mv.friends set accepted = true, since = now() where asker = o and target = v and not accepted;
  else
    delete from mv.friends where (asker = v and target = o) or (asker = o and target = v);
  end if;
  if not found then return jsonb_build_object('ok', false, 'error', 'ERR_NO_REQUEST'); end if;
  return jsonb_build_object('ok', true);
end $fn$;

do $do$
declare f text;
begin
  foreach f in array array['mv_friends(text, jsonb)', 'mv_friend_add(text, text)', 'mv_friend_set(text, text, boolean)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
    execute 'grant execute on function public.' || f || ' to anon';
  end loop;
end $do$;
revoke all on all functions in schema mv from public, anon, authenticated;
notify pgrst, 'reload schema';
