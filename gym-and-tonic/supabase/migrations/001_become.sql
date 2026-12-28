-- Become: one diary, shared by its owner and the people the owner adds.
-- The browser may only call the become_* functions below. The tables sit in a schema the web API doesn't show.
create extension if not exists pgcrypto with schema extensions;
create schema if not exists become;
revoke all on schema become from public;

create table become.people (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(name) between 1 and 40),
  role text not null check (role in ('owner', 'trainer')),
  pin bytea,                          -- encrypted, not hashed: the owner wants to read the PINs back. Null = chosen at first login
  pin_ver int not null default 0,
  created_at timestamptz not null default now()
);
create unique index one_owner on become.people (role) where role = 'owner';

create table become.links (           -- private invitations; only a hash is kept
  hash bytea primary key,
  person uuid not null references become.people on delete cascade,
  uses int not null default 0, fails int not null default 0, locked_until timestamptz,
  expires_at timestamptz not null default now() + interval '7 days'
);
create index on become.links (person);

create table become.devices (
  hash bytea primary key,             -- of the long random key kept on the device
  person uuid not null references become.people on delete cascade,
  fails int not null default 0, locked_until timestamptz,
  created_at timestamptz not null default now(), seen_at timestamptz not null default now()
);
create index on become.devices (person);

create sequence become.rev;
create table become.entries (
  kind text not null, id text not null,
  data jsonb,                         -- null = deleted
  rev bigint not null, by uuid, made_by uuid, at timestamptz not null default now(),
  primary key (kind, id)
);
create index on become.entries (rev);
alter table become.people enable row level security;
alter table become.links enable row level security;
alter table become.devices enable row level security;
alter table become.entries enable row level security;

-- The key that scrambles the PINs lives in Supabase's Vault, not next to them.
select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'become_pin_key');

/* ---------------------------------------------------------------- helpers, not callable from outside */
create function become.key() returns text language sql stable set search_path = '' as
$$ select decrypted_secret from vault.decrypted_secrets where name = 'become_pin_key' $$;
create function become.lock_pin(p text) returns bytea language sql volatile set search_path = '' as
$$ select extensions.pgp_sym_encrypt(p, become.key()) $$;
create function become.read_pin(p bytea) returns text language sql stable set search_path = '' as
$$ select extensions.pgp_sym_decrypt(p, become.key()) $$;
create function become.h(t text) returns bytea language sql immutable set search_path = '' as
$$ select sha256(convert_to(coalesce(t, ''), 'UTF8')) $$;
create function become.token() returns text language sql volatile set search_path = '' as
$$ select translate(encode(extensions.gen_random_bytes(24), 'base64'), '+/=', '-_') $$;

create function become.new_link(p uuid) returns text language plpgsql set search_path = '' as $$
declare t text := become.token();
begin
  delete from become.links where person = p;
  insert into become.links (hash, person) values (become.h(t), p);
  return t;
end $$;

-- Backup way in. Only from the Supabase dashboard (SQL Editor): select become.owner_link();
create function become.owner_link() returns text language sql volatile set search_path = '' as
$$ select '#join=' || become.new_link(id) from become.people where role = 'owner' $$;

-- Checks a PIN for a device. 5 wrong tries = wait 15 minutes.
create function become.check_pin(d become.devices, p text) returns jsonb language plpgsql set search_path = '' as $$
declare x become.people; n int;
begin
  perform 1 from become.devices where hash = d.hash for update;
  select * into d from become.devices where hash = d.hash;
  if d.locked_until > now() then return jsonb_build_object('error', 'wait', 'seconds', ceil(extract(epoch from d.locked_until - now()))); end if;
  select * into x from become.people where id = d.person;
  if x.pin is not null and become.read_pin(x.pin) = p then
    update become.devices set fails = 0, locked_until = null where hash = d.hash;
    return null;
  end if;
  n := d.fails + 1;
  update become.devices set fails = case when n >= 5 then 0 else n end, locked_until = case when n >= 5 then now() + interval '15 minutes' end where hash = d.hash;
  return case when n >= 5 then jsonb_build_object('error', 'wait', 'seconds', 900) else jsonb_build_object('error', 'pin', 'left', 5 - n) end;
end $$;

/* ---------------------------------------------------------------- what the app calls. Failures are returned, never raised, so wrong tries stay counted */
create function public.become_link(link text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  select p.* into r from become.links l join become.people p on p.id = l.person
    where l.hash = become.h(link) and l.expires_at > now() and l.uses < 5;
  if not found then return '{"error":"link"}'; end if;
  return jsonb_build_object('name', r.name, 'role', r.role, 'choose', r.pin is null);
end $$;

create function public.become_join(link text, pin text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare l become.links; x become.people; t text; n int;
begin
  if coalesce(pin, '') !~ '^[0-9]{4}$' then return '{"error":"input"}'; end if;
  select * into l from become.links where hash = become.h(link) and expires_at > now() and uses < 5 for update;
  if not found then return '{"error":"link"}'; end if;
  if l.locked_until > now() then return jsonb_build_object('error', 'wait', 'seconds', ceil(extract(epoch from l.locked_until - now()))); end if;
  select * into x from become.people where id = l.person for update;
  if x.pin is null then
    update become.people set pin = become.lock_pin(become_join.pin), pin_ver = pin_ver + 1 where id = x.id returning * into x;
  elsif become.read_pin(x.pin) <> become_join.pin then
    n := l.fails + 1;
    update become.links set fails = case when n >= 5 then 0 else n end, locked_until = case when n >= 5 then now() + interval '15 minutes' end where hash = l.hash;
    return case when n >= 5 then jsonb_build_object('error', 'wait', 'seconds', 900) else jsonb_build_object('error', 'pin', 'left', 5 - n) end;
  end if;
  update become.links set uses = uses + 1, fails = 0, locked_until = null where hash = l.hash;
  t := become.token() || become.token();
  insert into become.devices (hash, person) values (become.h(t), x.id);
  return jsonb_build_object('token', t, 'name', x.name, 'role', x.role, 'pin_ver', x.pin_ver);
end $$;

create function public.become_unlock(token text, pin text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare d become.devices; x become.people; e jsonb;
begin
  select * into d from become.devices where hash = become.h(token);
  if not found then return '{"error":"signed_out"}'; end if;
  e := become.check_pin(d, pin);
  if e is not null then return e; end if;
  select * into x from become.people where id = d.person;
  return jsonb_build_object('name', x.name, 'role', x.role, 'pin_ver', x.pin_ver);
end $$;

create function public.become_who(token text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r text;
begin
  select p.role into r from become.devices d join become.people p on p.id = d.person where d.hash = become.h(token);
  return case when r is null then '{"error":"signed_out"}'::jsonb else jsonb_build_object('role', r) end;
end $$;

create function public.become_logout(token text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  delete from become.devices where hash = become.h(token);
  return '{"ok":true}';
end $$;

-- Sends this device's changes and brings back everyone else's.
-- rows: [{k: kind, i: id, d: data or null when deleted, b: the revision the change was based on}]
create function public.become_sync(token text, since bigint, rows jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  dv become.devices; x become.people; r record; o become.entries; had boolean; dat jsonb; v bigint;
  sees text[]; writes text[]; saved jsonb := '[]'; back jsonb := '[]'; pulled jsonb; more boolean;
begin
  select * into dv from become.devices where hash = become.h(token);
  if not found then return '{"error":"signed_out"}'; end if;
  select * into x from become.people where id = dv.person;
  update become.devices set seen_at = now() where hash = dv.hash and seen_at < now() - interval '1 minute';
  writes := case x.role when 'owner' then array['workouts', 'attendance', 'custom', 'settings', 'payments', 'food', 'profile'] else array['workouts', 'attendance', 'custom'] end;
  sees := writes || array['settings'];
  if jsonb_typeof(rows) = 'array' and jsonb_array_length(rows) > 0 then
    if jsonb_array_length(rows) > 300 then return '{"error":"input"}'; end if;
    perform pg_advisory_xact_lock(727001); -- one writer at a time, so revisions appear in order
    for r in select e->>'k' k, e->>'i' i, nullif(e->'d', 'null'::jsonb) d, coalesce((e->>'b')::bigint, 0) b from jsonb_array_elements(rows) e loop
      if r.k is null or r.i !~ '^[A-Za-z0-9_-]{1,60}$' or not (r.k = any (writes)) or length(r.d::text) > 100000 then continue; end if;
      select * into o from become.entries where kind = r.k and id = r.i;
      had := found;
      if had and o.data is not distinct from r.d then saved := saved || jsonb_build_object('k', r.k, 'i', r.i, 'r', o.rev); continue; end if;
      if not had and r.d is null then saved := saved || jsonb_build_object('k', r.k, 'i', r.i, 'r', 0); continue; end if;
      if had and o.rev <> r.b then back := back || jsonb_build_object('k', r.k, 'i', r.i, 'r', o.rev, 'd', o.data); continue; end if;
      if r.d is null and x.role <> 'owner' and r.k in ('workouts', 'attendance') and o.made_by is distinct from x.id then
        back := back || jsonb_build_object('k', r.k, 'i', r.i, 'r', o.rev, 'd', o.data, 'no', true); continue; -- only the owner removes other people's entries
      end if;
      v := nextval('become.rev');
      insert into become.entries (kind, id, data, rev, by, made_by) values (r.k, r.i, r.d, v, x.id, x.id)
        on conflict (kind, id) do update set data = excluded.data, rev = excluded.rev, by = excluded.by, at = now(),
          made_by = case when become.entries.data is null then excluded.made_by else become.entries.made_by end;
      saved := saved || jsonb_build_object('k', r.k, 'i', r.i, 'r', v);
    end loop;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('k', kind, 'i', id, 'r', rev, 'd', data) order by rev), '[]') into pulled
    from (select * from become.entries where rev > coalesce(since, 0) and kind = any (sees) order by rev limit 500) q;
  more := jsonb_array_length(pulled) = 500;
  return jsonb_build_object('name', x.name, 'role', x.role, 'pin_ver', x.pin_ver, 'saved', saved, 'back', back, 'rows', pulled, 'more', more);
end $$;

-- The People page. Owner only, and the owner's PIN goes with every request.
create function public.become_people(token text, pin text, op text, who uuid default null, name text default null, new_pin text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare d become.devices; me become.people; t become.people; e jsonb; link text; clean text := left(btrim(regexp_replace(coalesce(become_people.name, ''), '\s+', ' ', 'g')), 40);
begin
  select * into d from become.devices where hash = become.h(become_people.token);
  if not found then return '{"error":"signed_out"}'; end if;
  select * into me from become.people where id = d.person;
  if me.role <> 'owner' then return '{"error":"owner"}'; end if;
  e := become.check_pin(d, become_people.pin);
  if e is not null then return e; end if;
  if op in ('add', 'pin') then
    if coalesce(new_pin, '') !~ '^[0-9]{4}$' then return '{"error":"input"}'; end if;
    if exists (select 1 from become.people p where p.pin is not null and become.read_pin(p.pin) = new_pin and p.id is distinct from who) then return '{"error":"pin_used"}'; end if;
  end if;
  if op in ('add', 'rename') and clean = '' then return '{"error":"input"}'; end if;
  if op not in ('list', 'add') then
    select * into t from become.people where id = who;
    if not found then return '{"error":"gone"}'; end if;
  end if;
  if op = 'add' then
    if (select count(*) from become.people) >= 20 then return '{"error":"full"}'; end if;
    insert into become.people (name, role, pin, pin_ver) values (clean, 'trainer', become.lock_pin(new_pin), 1) returning * into t;
    link := become.new_link(t.id);
  elsif op = 'pin' then update become.people set pin = become.lock_pin(new_pin), pin_ver = pin_ver + 1 where id = who;
  elsif op = 'rename' then update become.people set name = clean where id = who;
  elsif op = 'link' then link := become.new_link(who);
  elsif op = 'logout' then
    delete from become.devices where person = who and hash <> d.hash;
    delete from become.links where person = who;
  elsif op = 'remove' then
    if t.role = 'owner' then return '{"error":"owner"}'; end if;
    delete from become.people where id = who;
  end if;
  return jsonb_build_object('link', link, 'id', t.id, 'pin_ver', (select pin_ver from become.people where id = me.id), 'people', (
    select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'role', p.role, 'pin', become.read_pin(p.pin),
      'devices', (select count(*) from become.devices v where v.person = p.id), 'seen', (select max(seen_at) from become.devices v where v.person = p.id))
      order by p.role, p.created_at) from become.people p));
end $$;

revoke all on all functions in schema become from public;
do $$ declare f text; begin
  foreach f in array array['become_link(text)', 'become_join(text,text)', 'become_unlock(text,text)', 'become_who(text)', 'become_logout(text)', 'become_sync(text,bigint,jsonb)', 'become_people(text,text,text,uuid,text,text)'] loop
    execute 'revoke all on function public.' || f || ' from public, authenticated';
    execute 'grant execute on function public.' || f || ' to anon';
  end loop;
end $$;

insert into become.people (name, role) values ('Me', 'owner');
