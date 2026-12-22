create table profiles(id uuid primary key references auth.users on delete cascade, email text,
 role text not null default 'user' check(role in('user','admin')),
 status text not null default 'pending' check(status in('pending','approved','rejected','blocked','revoked')),
 created_at timestamptz default now(), last_login timestamptz);
create table logs(id bigint generated always as identity primary key, at timestamptz default now(), user_id uuid, action text);
create function new_user() returns trigger language plpgsql security definer set search_path=public as $$
begin insert into profiles(id,email) values(new.id,new.email); return new; end $$;
create trigger on_signup after insert on auth.users for each row execute function new_user();
-- admin powers require MFA (aal2)
create function is_admin() returns boolean language sql stable security definer set search_path=public as $$
select coalesce(auth.jwt()->>'aal'='aal2',false) and exists(select 1 from profiles where id=auth.uid() and role='admin') $$;
alter table profiles enable row level security;
alter table logs enable row level security;
create policy p_read on profiles for select using(id=auth.uid() or is_admin());
create policy l_read on logs for select using(is_admin());
create function set_status(target uuid, s text) returns void language plpgsql security definer set search_path=public as $$
begin
 if not is_admin() then raise exception 'Access Denied'; end if;
 update profiles set status=s where id=target and role<>'admin';
 insert into logs(user_id,action) values(auth.uid(), s||' -> '||target);
end $$;
create function touch_login() returns void language sql security definer set search_path=public as $$
update profiles set last_login=now() where id=auth.uid();
insert into logs(user_id,action) select auth.uid(),'login' where auth.uid() is not null $$;
-- permission check + rate limit (10 per minute)
create function use_agent() returns void language plpgsql security definer set search_path=public as $$
begin
 perform pg_advisory_xact_lock(hashtext(auth.uid()::text));
 if not exists(select 1 from profiles where id=auth.uid() and status='approved') then raise exception 'Access Denied'; end if;
 if (select count(*) from logs where user_id=auth.uid() and action='agent' and at>now()-interval '1 minute')>=10
  then raise exception 'Rate limit'; end if;
 insert into logs(user_id,action) values(auth.uid(),'agent');
end $$;
