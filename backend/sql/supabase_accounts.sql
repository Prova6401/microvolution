-- Account in rete (Supabase): nome utente, password e copia dei progressi. Eseguire dopo supabase_rooms.sql.
-- Tabelle in uno schema privato: la chiave pubblica del gioco può solo chiamare le funzioni mv_acc_* e mv_board.
-- La password non arriva mai qui: il gioco ne manda un'impronta, che viene protetta di nuovo con bcrypt.
create table if not exists mv.accounts (
  id uuid primary key default gen_random_uuid(), username text not null, username_key text not null unique,
  pass text not null, recovery text not null, created timestamptz not null default now(), saved timestamptz not null default now(),
  rev int not null default 1, xp bigint not null default 0, stats jsonb not null default '{}', doc jsonb not null);
create index if not exists accounts_xp on mv.accounts (xp desc);
create table if not exists mv.tokens (
  hash text primary key, account uuid not null references mv.accounts (id) on delete cascade, seen timestamptz not null default now());
create index if not exists tokens_account on mv.tokens (account);
create table if not exists mv.attempts (key text primary key, n int not null, until timestamptz not null);
alter table mv.accounts enable row level security;
alter table mv.tokens enable row level security;
alter table mv.attempts enable row level security;

create or replace function mv.sha(p text) returns text language sql immutable set search_path = '' as
$fn$ select encode(sha256(convert_to(p, 'utf8')), 'hex') $fn$;

-- Impronta dell'indirizzo di chi chiama: serve solo ai limiti di frequenza e sparisce da sola.
create or replace function mv.ip() returns text language sql stable set search_path = '' as
$fn$ select mv.sha(coalesce(h ->> 'cf-connecting-ip', split_part(h ->> 'x-forwarded-for', ',', 1), '-'))
  from (select nullif(current_setting('request.headers', true), '')::jsonb as h) x $fn$;

-- Conta un tentativo. false = troppi in questo intervallo.
create or replace function mv.hit(p_key text, p_max int, p_window interval) returns boolean language plpgsql set search_path = '' as $fn$
declare k int;
begin
  if random() < 0.02 then delete from mv.attempts where until < now(); end if;
  insert into mv.attempts as a (key, n, until) values (p_key, 1, now() + p_window)
    on conflict (key) do update set n = case when a.until < now() then 1 else a.n + 1 end,
      until = case when a.until < now() then now() + p_window else a.until end
    returning n into k;
  return k <= p_max;
end $fn$;

create or replace function mv.random_code(p_len int) returns text language plpgsql volatile set search_path = '' as $fn$
declare b bytea := extensions.gen_random_bytes(p_len); s text := '';
begin
  for i in 0 .. p_len - 1 loop s := s || substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', (get_byte(b, i) & 31) + 1, 1); end loop;
  return s;
end $fn$;

create or replace function mv.new_token(p_account uuid) returns text language plpgsql volatile set search_path = '' as $fn$
declare t text := encode(extensions.gen_random_bytes(32), 'hex');
begin
  delete from mv.tokens where account = p_account and seen < now() - interval '180 days';
  insert into mv.tokens (hash, account) values (mv.sha(t), p_account);
  return t;
end $fn$;

create or replace function mv.new_recovery(p_account uuid) returns text language plpgsql volatile set search_path = '' as $fn$
declare c text := mv.random_code(5) || '-' || mv.random_code(5) || '-' || mv.random_code(5);
begin
  update mv.accounts set recovery = mv.sha(p_account::text || c) where id = p_account;
  return c;
end $fn$;

-- Coerenza dei progressi: il saldo deve essere la somma del registro e i totali devono essere possibili nel tempo passato.
-- Le partite sono ospitate dai giocatori: questo ferma i valori inventati, non certifica ogni singola ricompensa.
create or replace function mv.verify(p_doc jsonb, p_created timestamptz) returns text language plpgsql stable set search_path = '' as $fn$
declare total numeric; earned numeric; grants int; minutes numeric;
begin
  if jsonb_typeof(p_doc) is distinct from 'object' or length(p_doc::text) > 900000
     or jsonb_typeof(p_doc -> 'ledger') is distinct from 'array' or jsonb_typeof(p_doc -> 'creatures') is distinct from 'array'
     or jsonb_typeof(p_doc -> 'owned') is distinct from 'array' or jsonb_typeof(p_doc -> 'stats') is distinct from 'object'
     or jsonb_typeof(p_doc -> 'xp') is distinct from 'number' or jsonb_typeof(p_doc -> 'dna') is distinct from 'number'
     or jsonb_typeof(p_doc -> 'name') is distinct from 'string' or length(p_doc ->> 'name') > 24
     or jsonb_array_length(p_doc -> 'creatures') > 64 or jsonb_array_length(p_doc -> 'ledger') > 1700 then return 'ERR_CLOUD_DATA'; end if;
  select coalesce(sum((e ->> 'amount')::numeric), 0), coalesce(sum(greatest((e ->> 'amount')::numeric, 0)), 0),
         count(*) filter (where e ->> 'type' = 'grant') into total, earned, grants from jsonb_array_elements(p_doc -> 'ledger') e;
  if total <> (p_doc ->> 'dna')::numeric or total < 0 or grants <> 1 then return 'ERR_CLOUD_DATA'; end if;
  minutes := least(greatest(extract(epoch from p_created - timestamptz '2026-12-25') / 60, 0), 43200) + greatest(extract(epoch from now() - p_created) / 60, 0);
  if (p_doc ->> 'xp')::numeric not between 0 and 40000 + 500 * minutes or earned > 62000 + 200 * minutes then return 'ERR_CLOUD_DATA'; end if;
  return '';
exception when others then return 'ERR_CLOUD_DATA';
end $fn$;

create or replace function public.mv_acc_register(p_name text, p_pass text, p_doc jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare v_name text := btrim(coalesce(p_name, '')); v_id uuid; v_err text; v_code text;
begin
  if v_name !~ '^[[:alnum:]][[:alnum:] _-]{1,14}[[:alnum:]]$' then return jsonb_build_object('ok', false, 'error', 'ERR_USERNAME'); end if;
  if p_pass is null or p_pass !~ '^[0-9a-f]{64}$' then return jsonb_build_object('ok', false, 'error', 'ERR_PASSWORD'); end if;
  if not mv.hit('signup:' || mv.ip(), 12, interval '1 hour') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  v_err := mv.verify(p_doc, now());
  if v_err <> '' then return jsonb_build_object('ok', false, 'error', v_err); end if;
  insert into mv.accounts (username, username_key, pass, recovery, xp, stats, doc)
    values (v_name, lower(v_name), extensions.crypt(p_pass, extensions.gen_salt('bf', 10)), '', (p_doc ->> 'xp')::numeric, p_doc -> 'stats', p_doc)
    on conflict (username_key) do nothing returning id into v_id;
  if v_id is null then return jsonb_build_object('ok', false, 'error', 'ERR_USERNAME_TAKEN'); end if;
  v_code := mv.new_recovery(v_id);
  return jsonb_build_object('ok', true, 'name', v_name, 'token', mv.new_token(v_id), 'recovery', v_code, 'rev', 1);
end $fn$;

create or replace function public.mv_acc_login(p_name text, p_pass text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare a mv.accounts; k text := lower(btrim(coalesce(p_name, ''))); good boolean;
begin
  if not mv.hit('ip:' || mv.ip(), 60, interval '5 minutes') or not mv.hit('login:' || left(k, 40), 10, interval '5 minutes') then
    return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  select * into a from mv.accounts where username_key = k;
  -- Stesso lavoro anche se il nome non esiste: la durata non rivela quali account ci sono.
  good := extensions.crypt(left(coalesce(p_pass, ''), 72), coalesce(a.pass, extensions.gen_salt('bf', 10))) = coalesce(a.pass, '');
  if a.id is null or not good then return jsonb_build_object('ok', false, 'error', 'ERR_LOGIN'); end if;
  delete from mv.attempts where key = 'login:' || left(k, 40);
  return jsonb_build_object('ok', true, 'name', a.username, 'token', mv.new_token(a.id), 'rev', a.rev, 'doc', a.doc);
end $fn$;

create or replace function public.mv_acc_recover(p_name text, p_code text, p_pass text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare a mv.accounts; k text := lower(btrim(coalesce(p_name, ''))); v_code text;
begin
  if p_pass is null or p_pass !~ '^[0-9a-f]{64}$' then return jsonb_build_object('ok', false, 'error', 'ERR_PASSWORD'); end if;
  if not mv.hit('ip:' || mv.ip(), 60, interval '5 minutes') or not mv.hit('recover:' || left(k, 40), 5, interval '15 minutes') then
    return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  select * into a from mv.accounts where username_key = k;
  if a.id is null or a.recovery <> mv.sha(a.id::text || upper(btrim(coalesce(p_code, '')))) then return jsonb_build_object('ok', false, 'error', 'ERR_RECOVERY'); end if;
  update mv.accounts set pass = extensions.crypt(p_pass, extensions.gen_salt('bf', 10)) where id = a.id;
  delete from mv.tokens where account = a.id;
  v_code := mv.new_recovery(a.id);
  return jsonb_build_object('ok', true, 'name', a.username, 'token', mv.new_token(a.id), 'recovery', v_code, 'rev', a.rev, 'doc', a.doc);
end $fn$;

create or replace function mv.session(p_token text) returns uuid language plpgsql volatile set search_path = '' as $fn$
declare v uuid;
begin
  update mv.tokens set seen = now() where hash = mv.sha(coalesce(p_token, '')) and seen > now() - interval '180 days' returning account into v;
  return v;
end $fn$;

-- Progressi salvati. Se il dispositivo ha già la stessa revisione, i dati non vengono rispediti.
create or replace function public.mv_acc_load(p_token text, p_rev int)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare a mv.accounts; v uuid := mv.session(p_token);
begin
  select * into a from mv.accounts where id = v;
  if a.id is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  if a.rev = p_rev then return jsonb_build_object('ok', true, 'rev', a.rev, 'name', a.username); end if;
  return jsonb_build_object('ok', true, 'rev', a.rev, 'name', a.username, 'doc', a.doc);
end $fn$;

-- Salva i progressi. Se nel frattempo ha salvato un altro dispositivo, non sovrascrive: restituisce quelli presenti.
create or replace function public.mv_acc_save(p_token text, p_rev int, p_doc jsonb, p_force boolean)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare a mv.accounts; v uuid := mv.session(p_token); v_err text; v_more int := 0; v_line text; v_kept jsonb;
begin
  select * into a from mv.accounts where id = v for update;
  if a.id is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  if not mv.hit('save:' || v::text, 120, interval '10 minutes') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  if a.rev is distinct from p_rev and p_force is not true then
    return jsonb_build_object('ok', false, 'error', 'ERR_CLOUD_CONFLICT', 'rev', a.rev, 'doc', a.doc); end if;
  v_err := mv.verify(p_doc, a.created);
  if v_err <> '' then return jsonb_build_object('ok', false, 'error', v_err); end if;
  -- Il mondo più avanzato raggiunto non torna indietro, per esempio se è stato sbloccato da qui mentre si giocava.
  -- La copia unita prende un numero in più: il dispositivo la scarica al prossimo avvio.
  if jsonb_typeof(a.doc #> '{stats,world}') = 'number' and (a.doc #>> '{stats,world}')::numeric
     > (case when jsonb_typeof(p_doc #> '{stats,world}') = 'number' then (p_doc #>> '{stats,world}')::numeric else 0 end) then
    p_doc := jsonb_set(p_doc, '{stats,world}', a.doc #> '{stats,world}'); v_more := 1;
  end if;
  -- I caratteri genetici già confermati di un essere sono permanenti: nemmeno un salvataggio forzato da un altro dispositivo li cambia.
  if jsonb_typeof(a.doc -> 'genetics') = 'object' and jsonb_typeof(p_doc -> 'races') = 'object' then
    for v_line in select key from jsonb_each(a.doc -> 'genetics') loop
      if a.doc #>> array['races', v_line] = p_doc #>> array['races', v_line] and jsonb_typeof(a.doc #> array['genetics', v_line, 'traits']) = 'object' then
        v_kept := coalesce(p_doc #> array['genetics', v_line, 'traits'], '{}'::jsonb) || (a.doc #> array['genetics', v_line, 'traits']);
        if v_kept is distinct from p_doc #> array['genetics', v_line, 'traits'] then
          p_doc := jsonb_set(jsonb_set(p_doc, '{genetics}', coalesce(p_doc -> 'genetics', '{}'::jsonb)), array['genetics', v_line], jsonb_build_object('version', 1, 'traits', v_kept)); v_more := 1;
        end if;
      end if;
    end loop;
  end if;
  update mv.accounts set doc = p_doc, xp = (p_doc ->> 'xp')::numeric, stats = p_doc -> 'stats', rev = a.rev + 1 + v_more, saved = now() where id = a.id;
  return jsonb_build_object('ok', true, 'rev', a.rev + 1);
end $fn$;

create or replace function public.mv_acc_logout(p_token text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  delete from mv.tokens where hash = mv.sha(coalesce(p_token, ''));
  return jsonb_build_object('ok', true);
end $fn$;

-- Cancella l'account e tutto ciò che contiene. Serve anche la password.
create or replace function public.mv_acc_delete(p_token text, p_pass text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare a mv.accounts; v uuid := mv.session(p_token);
begin
  select * into a from mv.accounts where id = v;
  if a.id is null then return jsonb_build_object('ok', false, 'error', 'ERR_SESSION'); end if;
  if not mv.hit('delete:' || v::text, 5, interval '15 minutes') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  if extensions.crypt(left(coalesce(p_pass, ''), 72), a.pass) <> a.pass then return jsonb_build_object('ok', false, 'error', 'ERR_LOGIN'); end if;
  delete from mv.accounts where id = a.id;
  return jsonb_build_object('ok', true);
end $fn$;

create or replace function public.mv_board(p_stat text)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
begin
  if not mv.hit('board:' || mv.ip(), 60, interval '1 minute') then return jsonb_build_object('ok', false, 'error', 'ERR_RATE'); end if;
  if p_stat is null or p_stat not in ('xp', 'max_mass', 'best_life_s', 'kills', 'algae_eaten', 'zones_found') then return jsonb_build_object('ok', false, 'error', 'ERR_STAT'); end if;
  return jsonb_build_object('ok', true, 'rows', coalesce((select jsonb_agg(jsonb_build_object('name', t.username, 'value', t.v) order by t.v desc) from (
    select username, round(case when p_stat = 'xp' then xp when jsonb_typeof(stats -> p_stat) = 'number' then (stats ->> p_stat)::numeric else 0 end) as v
    from mv.accounts order by v desc limit 50) t where t.v > 0), '[]'::jsonb));
end $fn$;

do $do$
declare f text;
begin
  foreach f in array array['mv_acc_register(text, text, jsonb)', 'mv_acc_login(text, text)', 'mv_acc_recover(text, text, text)', 'mv_acc_load(text, int)',
    'mv_acc_save(text, int, jsonb, boolean)', 'mv_acc_logout(text)', 'mv_acc_delete(text, text)', 'mv_board(text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
    execute 'grant execute on function public.' || f || ' to anon';
  end loop;
end $do$;
revoke all on all functions in schema mv from public, anon, authenticated;
notify pgrst, 'reload schema';
