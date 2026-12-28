-- Private links become short codes a person can type, like K7M4-Q2XP. Links made before this keep working.
create or replace function become.new_link(p uuid) returns text language plpgsql set search_path = '' as $$
declare abc constant text := '23456789ABCDEFGHJKMNPQRSTUVWXYZ'; b bytea := extensions.gen_random_bytes(16); t text := '';
begin
  for i in 0..7 loop t := t || substr(abc, 1 + (get_byte(b, i * 2) * 256 + get_byte(b, i * 2 + 1)) % 31, 1); end loop;
  delete from become.links where person = p;
  insert into become.links (hash, person) values (become.h(t), p);
  return left(t, 4) || '-' || right(t, 4);
end $$;
create or replace function become.owner_link() returns text language sql volatile set search_path = '' as
$$ select become.new_link(id) from become.people where role = 'owner' $$;

-- Small letters, spaces and dashes don't matter in a short code
create function become.clean_code(t text) returns text language sql immutable set search_path = '' as
$$ select case when length(regexp_replace(t, '[^A-Za-z0-9]', '', 'g')) = 8 then upper(regexp_replace(t, '[^A-Za-z0-9]', '', 'g')) else t end $$;

-- Short codes can be guessed at, so wrong ones are counted for everyone together: 500 an hour, then nobody can try until the hour is over.
create table become.guesses (one boolean primary key default true check (one), since timestamptz not null default now(), n int not null default 0);
alter table become.guesses enable row level security;
insert into become.guesses default values;
create function become.guess_wait() returns jsonb language sql stable set search_path = '' as
$$ select jsonb_build_object('error', 'wait', 'seconds', ceil(extract(epoch from since + interval '1 hour' - now()))) from become.guesses where n >= 500 and since > now() - interval '1 hour' $$;
create function become.wrong_code() returns jsonb language plpgsql set search_path = '' as $$
begin
  update become.guesses set n = case when since > now() - interval '1 hour' then n + 1 else 1 end, since = case when since > now() - interval '1 hour' then since else now() end;
  return '{"error":"link"}';
end $$;

create or replace function public.become_link(link text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r record; w jsonb := become.guess_wait();
begin
  if w is not null then return w; end if;
  select p.* into r from become.links l join become.people p on p.id = l.person
    where l.hash = become.h(become.clean_code(link)) and l.expires_at > now() and l.uses < 5;
  if not found then return become.wrong_code(); end if;
  return jsonb_build_object('name', r.name, 'role', r.role, 'choose', r.pin is null);
end $$;

create or replace function public.become_join(link text, pin text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare l become.links; x become.people; t text; n int; w jsonb := become.guess_wait();
begin
  if w is not null then return w; end if;
  if coalesce(pin, '') !~ '^[0-9]{4}$' then return '{"error":"input"}'; end if;
  select * into l from become.links where hash = become.h(become.clean_code(link)) and expires_at > now() and uses < 5 for update;
  if not found then return become.wrong_code(); end if;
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
revoke all on all functions in schema become from public;
