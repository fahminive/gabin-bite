-- ============================================================
-- GabinBite bagian 3: AUTH + HARDENING
-- 1. Import user Laravel -> Supabase Auth (bcrypt $2y$ -> $2a$,
--    algoritma identik: password lama tetap jalan)
-- 2. gb_user_map: pemetaan auth uuid <-> user bisnis (role + mitra)
-- 3. Helper identitas utk RPC (gb_current_user_id / role / mitra)
-- 4. Hardening: functions SECURITY DEFINER, execute hanya utk
--    authenticated, RLS deny-all di schema gabinbite (web Laravel
--    tetap jalan karena konek sbg postgres superuser = bypass RLS)
-- ============================================================

-- ===== 1. Tabel pemetaan user =====
create table if not exists public.gb_user_map (
  user_uuid uuid primary key,
  user_id integer not null unique,
  email text not null,
  name text,
  role text not null,
  mitra_id integer,
  created_at timestamptz not null default now()
);

-- ===== 2. Import ke auth.users =====
-- uuid deterministik: lpad(to_hex(user_id)) -> bisa di-petakan balik.
-- Prefix $2y$ (PHP bcrypt) diganti $2a$ (format GoTrue; hasil verifikasi
-- hash identik — teruji dgn crypt()).
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, created_at, updated_at,
  raw_app_meta_data, raw_user_meta_data, is_sso_user, is_anonymous
)
select
  '00000000-0000-0000-0000-000000000000',
  lpad(to_hex(u.id), 32, '0')::uuid,
  'authenticated',
  'authenticated',
  lower(u.email),
  '$2a$' || substring(u.password from 5),
  now(), now(), now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  jsonb_build_object('name', u.name, 'role', u.role),
  false,
  false
from gabinbite.users u
where u.email is not null
on conflict (id) do update
  set encrypted_password = excluded.encrypted_password,
      email = excluded.email,
      raw_user_meta_data = excluded.raw_user_meta_data,
      updated_at = now();

-- ===== 3. Import ke auth.identities (wajib: sub harus = user id) =====
insert into auth.identities (
  id, user_id, identity_data, provider, provider_id,
  last_sign_in_at, created_at, updated_at
)
select
  gen_random_uuid(),
  lpad(to_hex(u.id), 32, '0')::uuid,
  jsonb_build_object(
    'sub', lpad(to_hex(u.id), 32, '0'),
    'email', lower(u.email)
  ),
  'email',
  lower(u.email),
  now(), now(), now()
from gabinbite.users u
where u.email is not null
on conflict do nothing;

-- ===== 4. Isi gb_user_map =====
insert into public.gb_user_map (user_uuid, user_id, email, name, role, mitra_id)
select
  lpad(to_hex(u.id), 32, '0')::uuid,
  u.id,
  lower(u.email),
  u.name,
  u.role,
  m.id
from gabinbite.users u
left join gabinbite.mitras m on m.user_id = u.id
where u.email is not null
on conflict (user_id) do update
  set email = excluded.email,
      name = excluded.name,
      role = excluded.role,
      mitra_id = excluded.mitra_id;

-- ===== 5. Helper identitas (dipakai RPC + RLS policy kalau perlu) =====
create or replace function public.gb_current_user_uuid()
returns uuid
language sql
stable
as $$
  select auth.uid();
$$;

create or replace function public.gb_current_user_id()
returns integer
language sql
stable
as $$
  select user_id from public.gb_user_map where user_uuid = auth.uid();
$$;

create or replace function public.gb_current_role()
returns text
language sql
stable
as $$
  select role from public.gb_user_map where user_uuid = auth.uid();
$$;

create or replace function public.gb_current_mitra_id()
returns integer
language sql
stable
as $$
  select mitra_id from public.gb_user_map where user_uuid = auth.uid();
$$;

-- Profil utk screen mobile (dipanggil setelah login)
create or replace function public.gb_current_user()
returns json
language sql
stable
as $$
  select json_build_object(
    'user_id', m.user_id,
    'uuid', m.user_uuid,
    'name', m.name,
    'email', m.email,
    'role', m.role,
    'mitra_id', m.mitra_id,
    'mitra', case when mt.id is null then null
      else json_build_object('id', mt.id, 'kode', mt.kode, 'nama', mt.nama) end
  )
  from public.gb_user_map m
  left join gabinbite.mitras mt on mt.id = m.mitra_id
  where m.user_uuid = auth.uid();
$$;

-- ===== 6. Hardening: semua gb_* function jadi SECURITY DEFINER =====
-- (mobile memanggil via anon/authenticated key; functions berjalan sbg
--  postgres pemilik sehingga tidak terkena RLS, sementara akses tabel
--  langsung tetap tertutup).
with gb_funcs as (
  select oid::regprocedure as fn
  from pg_proc
  where pronamespace = 'public'::regnamespace
    and proname like 'gb_%'
    and prokind = 'f'
)
select 'alter function ' || fn::text
  || ' security definer set search_path = public, gabinbite, pg_temp'
from gb_funcs
\gexec

-- ===== 7. Execute: revoke anon, grant authenticated =====
revoke execute on all functions in schema public from anon;
revoke execute on all functions in schema public from public;
grant execute on all functions in schema public to authenticated;

-- ===== 8. RLS: kunci semua tabel bisnis (deny-all utk anon/authenticated;
--          tidak ada policy = semua akses mereka ditolak).
--          Web Laravel aman: konek sebagai postgres (superuser bypass RLS).
do $$
declare r record;
begin
  for r in
    select tablename from pg_tables
    where schemaname = 'gabinbite'
  loop
    execute format('alter table gabinbite.%I enable row level security', r.tablename);
  end loop;
end;
$$;

-- Tutup akses langsung ke schema bisnis (tabel hanya bisa disentuh
-- lewat RPC gb_*)
revoke usage on schema gabinbite from anon;
revoke usage on schema gabinbite from authenticated;
revoke all on all tables in schema gabinbite from anon;
revoke all on all tables in schema gabinbite from authenticated;
revoke all on all sequences in schema gabinbite from anon;
revoke all on all sequences in schema gabinbite from authenticated;
