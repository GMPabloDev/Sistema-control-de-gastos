create table public.categories (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  type text not null,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  constraint categories_name_not_blank check (name = btrim(name) and char_length(name) > 0),
  constraint categories_type_check check (type in ('income', 'expense'))
);

create unique index categories_user_type_name_unique_idx
  on public.categories (user_id, type, lower(name));

create index categories_user_archived_name_idx
  on public.categories (user_id, is_archived, name);

alter table public.categories enable row level security;

create policy "categories_select_own"
  on public.categories
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "categories_insert_own"
  on public.categories
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "categories_update_own"
  on public.categories
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "categories_delete_own"
  on public.categories
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

revoke all on table public.categories from public, anon;
revoke all on sequence public.categories_id_seq from public, anon;
grant select, insert, update, delete on table public.categories to authenticated;
grant usage, select on sequence public.categories_id_seq to authenticated;
