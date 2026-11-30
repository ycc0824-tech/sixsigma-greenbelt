-- 六標準差綠帶題庫：獨立 Schema（與工業工程管理 public 資料表分離）
-- 共用 industrial-engineering-study Supabase 專案的 Auth；學習資料獨立儲存於 sixsigma。

create schema if not exists sixsigma;
comment on schema sixsigma is '六標準差綠帶互動題庫專用資料 Schema；與工業工程管理資料分離。';

create table if not exists sixsigma.user_directory (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create table if not exists sixsigma.user_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb check (jsonb_typeof(answers) = 'object'),
  wrong jsonb not null default '[]'::jsonb check (jsonb_typeof(wrong) = 'array'),
  exam_history jsonb not null default '[]'::jsonb check (jsonb_typeof(exam_history) = 'array'),
  updated_at timestamptz not null default now()
);
create index if not exists sixsigma_user_directory_last_seen_idx on sixsigma.user_directory(last_seen_at desc);
create index if not exists sixsigma_user_state_updated_idx on sixsigma.user_state(updated_at desc);

alter table sixsigma.user_directory enable row level security;
alter table sixsigma.user_state enable row level security;

create or replace function public.ssgb_is_owner_admin()
returns boolean language sql stable security invoker set search_path = ''
as $$ select coalesce((auth.jwt() -> 'app_metadata' ->> 'ssgb_role') = 'admin', false); $$;
revoke all on function public.ssgb_is_owner_admin() from public, anon;
grant execute on function public.ssgb_is_owner_admin() to authenticated;

drop policy if exists "sixsigma directory owner or admin read" on sixsigma.user_directory;
create policy "sixsigma directory owner or admin read" on sixsigma.user_directory
for select to authenticated using ((select auth.uid()) = user_id or (select public.ssgb_is_owner_admin()));
drop policy if exists "sixsigma directory owner insert" on sixsigma.user_directory;
create policy "sixsigma directory owner insert" on sixsigma.user_directory
for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "sixsigma directory owner update" on sixsigma.user_directory;
create policy "sixsigma directory owner update" on sixsigma.user_directory
for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

drop policy if exists "sixsigma state owner or admin read" on sixsigma.user_state;
create policy "sixsigma state owner or admin read" on sixsigma.user_state
for select to authenticated using ((select auth.uid()) = user_id or (select public.ssgb_is_owner_admin()));
drop policy if exists "sixsigma state owner insert" on sixsigma.user_state;
create policy "sixsigma state owner insert" on sixsigma.user_state
for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "sixsigma state owner update" on sixsigma.user_state;
create policy "sixsigma state owner update" on sixsigma.user_state
for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

revoke all on all tables in schema sixsigma from public, anon;
grant usage on schema sixsigma to authenticated;
grant select, insert, update on sixsigma.user_directory, sixsigma.user_state to authenticated;

create or replace function public.ssgb_cloud_touch_user()
returns void language plpgsql security invoker set search_path = ''
as $$
begin
  if (select auth.uid()) is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  insert into sixsigma.user_directory(user_id, email, last_seen_at)
  values ((select auth.uid()), nullif(auth.jwt() ->> 'email', ''), now())
  on conflict (user_id) do update set email = excluded.email, last_seen_at = now();
end;
$$;

create or replace function public.ssgb_cloud_save_state(
  p_answers jsonb default '{}'::jsonb,
  p_wrong jsonb default '[]'::jsonb,
  p_exam_history jsonb default '[]'::jsonb
)
returns void language plpgsql security invoker set search_path = ''
as $$
begin
  if (select auth.uid()) is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  insert into sixsigma.user_state(user_id, answers, wrong, exam_history, updated_at)
  values ((select auth.uid()), coalesce(p_answers, '{}'::jsonb), coalesce(p_wrong, '[]'::jsonb), coalesce(p_exam_history, '[]'::jsonb), now())
  on conflict (user_id) do update set answers = excluded.answers, wrong = excluded.wrong, exam_history = excluded.exam_history, updated_at = now();
end;
$$;

create or replace function public.ssgb_cloud_get_state()
returns jsonb language sql stable security invoker set search_path = ''
as $$
  select coalesce(
    (select jsonb_build_object('answers', s.answers, 'wrong', s.wrong, 'exam_history', s.exam_history, 'updated_at', s.updated_at)
     from sixsigma.user_state s where s.user_id = (select auth.uid())),
    jsonb_build_object('answers', '{}'::jsonb, 'wrong', '[]'::jsonb, 'exam_history', '[]'::jsonb)
  );
$$;

create or replace function public.ssgb_cloud_admin_data()
returns jsonb language plpgsql stable security invoker set search_path = ''
as $$
declare v_directory jsonb; v_states jsonb;
begin
  if not (select public.ssgb_is_owner_admin()) then raise exception '六標準差管理者權限不足' using errcode = '42501'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', d.user_id, 'email', d.email, 'created_at', d.created_at, 'last_seen_at', d.last_seen_at) order by d.created_at desc), '[]'::jsonb)
  into v_directory from sixsigma.user_directory d;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', s.user_id, 'answers', s.answers, 'wrong', s.wrong, 'updated_at', s.updated_at)), '[]'::jsonb)
  into v_states from sixsigma.user_state s;
  return jsonb_build_object('directory', v_directory, 'states', v_states);
end;
$$;

revoke all on function public.ssgb_cloud_touch_user() from public, anon;
revoke all on function public.ssgb_cloud_save_state(jsonb, jsonb, jsonb) from public, anon;
revoke all on function public.ssgb_cloud_get_state() from public, anon;
revoke all on function public.ssgb_cloud_admin_data() from public, anon;
grant execute on function public.ssgb_cloud_touch_user() to authenticated;
grant execute on function public.ssgb_cloud_save_state(jsonb, jsonb, jsonb) to authenticated;
grant execute on function public.ssgb_cloud_get_state() to authenticated;
grant execute on function public.ssgb_cloud_admin_data() to authenticated;

comment on function public.ssgb_cloud_admin_data() is '六標準差管理者唯讀查詢；由 app_metadata.ssgb_role 驗證。';
