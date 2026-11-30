-- 六標準差綠帶題庫：期末考題庫專用資料表與 RPC
-- 本遷移已套用至 industrial-engineering-study Supabase 專案。
-- 與 300 題綜合題庫的 sixsigma.user_state 分離。

create table if not exists sixsigma.final_exam_state (
  user_id uuid primary key references auth.users(id) on delete cascade,
  answers jsonb not null default '{}'::jsonb check (jsonb_typeof(answers) = 'object'),
  wrong jsonb not null default '[]'::jsonb check (jsonb_typeof(wrong) = 'array'),
  exam_history jsonb not null default '[]'::jsonb check (jsonb_typeof(exam_history) = 'array'),
  updated_at timestamptz not null default now()
);
create index if not exists sixsigma_final_exam_state_updated_idx on sixsigma.final_exam_state(updated_at desc);
alter table sixsigma.final_exam_state enable row level security;
revoke all on sixsigma.final_exam_state from public, anon;
grant select, insert, update on sixsigma.final_exam_state to authenticated;

drop policy if exists "sixsigma final exam owner or admin read" on sixsigma.final_exam_state;
create policy "sixsigma final exam owner or admin read" on sixsigma.final_exam_state
for select to authenticated
using ((select auth.uid()) = user_id or (select public.ssgb_is_owner_admin()));
drop policy if exists "sixsigma final exam owner insert" on sixsigma.final_exam_state;
create policy "sixsigma final exam owner insert" on sixsigma.final_exam_state
for insert to authenticated with check ((select auth.uid()) = user_id);
drop policy if exists "sixsigma final exam owner update" on sixsigma.final_exam_state;
create policy "sixsigma final exam owner update" on sixsigma.final_exam_state
for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

create or replace function public.ssgb_cloud_get_final_exam_state()
returns jsonb language sql stable security invoker set search_path = ''
as $$
  select coalesce(
    (select jsonb_build_object('answers', f.answers, 'wrong', f.wrong, 'exam_history', f.exam_history, 'updated_at', f.updated_at)
     from sixsigma.final_exam_state f where f.user_id = (select auth.uid())),
    jsonb_build_object('answers', '{}'::jsonb, 'wrong', '[]'::jsonb, 'exam_history', '[]'::jsonb)
  );
$$;

create or replace function public.ssgb_cloud_save_final_exam_state(
  p_answers jsonb default '{}'::jsonb,
  p_wrong jsonb default '[]'::jsonb,
  p_exam_history jsonb default '[]'::jsonb
)
returns void language plpgsql security invoker set search_path = ''
as $$
begin
  if (select auth.uid()) is null then raise exception 'Authentication required' using errcode = '42501'; end if;
  insert into sixsigma.final_exam_state(user_id, answers, wrong, exam_history, updated_at)
  values ((select auth.uid()), coalesce(p_answers, '{}'::jsonb), coalesce(p_wrong, '[]'::jsonb), coalesce(p_exam_history, '[]'::jsonb), now())
  on conflict (user_id) do update set
    answers = excluded.answers, wrong = excluded.wrong, exam_history = excluded.exam_history, updated_at = now();
end;
$$;

revoke all on function public.ssgb_cloud_get_final_exam_state() from public, anon;
revoke all on function public.ssgb_cloud_save_final_exam_state(jsonb,jsonb,jsonb) from public, anon;
grant execute on function public.ssgb_cloud_get_final_exam_state() to authenticated;
grant execute on function public.ssgb_cloud_save_final_exam_state(jsonb,jsonb,jsonb) to authenticated;

create or replace function public.ssgb_cloud_admin_data()
returns jsonb language plpgsql stable security invoker set search_path = ''
as $$
declare v_directory jsonb; v_states jsonb; v_final_states jsonb;
begin
  if not (select public.ssgb_is_owner_admin()) then raise exception '六標準差管理者權限不足' using errcode = '42501'; end if;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', d.user_id, 'email', d.email, 'created_at', d.created_at, 'last_seen_at', d.last_seen_at) order by d.created_at desc), '[]'::jsonb)
  into v_directory from sixsigma.user_directory d;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', s.user_id, 'answers', s.answers, 'wrong', s.wrong, 'updated_at', s.updated_at)), '[]'::jsonb)
  into v_states from sixsigma.user_state s;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', f.user_id, 'answers', f.answers, 'wrong', f.wrong, 'updated_at', f.updated_at)), '[]'::jsonb)
  into v_final_states from sixsigma.final_exam_state f;
  return jsonb_build_object('directory', v_directory, 'states', v_states, 'final_exam_states', v_final_states);
end;
$$;
revoke all on function public.ssgb_cloud_admin_data() from public, anon;
grant execute on function public.ssgb_cloud_admin_data() to authenticated;
