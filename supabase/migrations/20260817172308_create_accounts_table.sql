create table public.accounts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  type text not null,
  currency text not null,
  opening_balance numeric(14, 2) not null,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  constraint accounts_name_not_blank check (name = btrim(name) and char_length(name) > 0),
  constraint accounts_type_check check (type in ('cash', 'bank')),
  constraint accounts_currency_check check (currency in ('PEN', 'USD')),
  constraint accounts_opening_balance_check check (opening_balance >= 0)
);

create index accounts_user_id_archived_idx
  on public.accounts (user_id, is_archived);

alter table public.accounts enable row level security;

create policy "accounts_select_own"
  on public.accounts
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "accounts_insert_own"
  on public.accounts
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "accounts_update_own"
  on public.accounts
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "accounts_delete_own"
  on public.accounts
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

revoke all on table public.accounts from public, anon;
revoke all on sequence public.accounts_id_seq from public, anon;
grant select, insert, update, delete on table public.accounts to authenticated;
grant usage, select on sequence public.accounts_id_seq to authenticated;
