create table public.category_budgets (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  category_id bigint not null,
  category_type text not null default 'expense',
  currency text not null,
  month_start date not null,
  amount numeric(14, 2) not null,
  created_at timestamptz not null default now(),
  constraint category_budgets_category_type_check check (category_type = 'expense'),
  constraint category_budgets_currency_check check (currency in ('PEN', 'USD')),
  constraint category_budgets_month_start_check check (extract(day from month_start) = 1),
  constraint category_budgets_amount_check check (amount > 0),
  constraint category_budgets_category_user_type_fkey
    foreign key (category_id, user_id, category_type)
    references public.categories (id, user_id, type)
    on delete restrict,
  constraint category_budgets_user_category_currency_month_key
    unique (user_id, category_id, currency, month_start)
);

create index category_budgets_user_month_idx
  on public.category_budgets (user_id, month_start);

create index category_budgets_category_user_type_idx
  on public.category_budgets (category_id, user_id, category_type);

alter table public.category_budgets enable row level security;

create policy "category_budgets_select_own"
  on public.category_budgets
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "category_budgets_insert_own"
  on public.category_budgets
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "category_budgets_update_own"
  on public.category_budgets
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "category_budgets_delete_own"
  on public.category_budgets
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create or replace function private.validate_category_budget()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  current_month_start date := date_trunc('month', current_date)::date;
  category_is_archived boolean;
begin
  if tg_op = 'DELETE' then
    if old.month_start < current_month_start then
      raise exception using
        errcode = '22023',
        message = 'CATEGORY_BUDGET_MONTH_CLOSED';
    end if;

    select category_row.is_archived
      into category_is_archived
    from public.categories as category_row
    where category_row.id = old.category_id
      and category_row.user_id = old.user_id
      and category_row.type = old.category_type;

    if category_is_archived then
      raise exception using
        errcode = '23514',
        message = 'CATEGORY_BUDGET_CATEGORY_ARCHIVED';
    end if;

    return old;
  end if;

  if new.month_start < current_month_start then
    raise exception using
      errcode = '22023',
      message = 'CATEGORY_BUDGET_MONTH_CLOSED';
  end if;

  if tg_op = 'UPDATE' and old.month_start < current_month_start then
    raise exception using
      errcode = '22023',
      message = 'CATEGORY_BUDGET_MONTH_CLOSED';
  end if;

  select category_row.is_archived
    into category_is_archived
  from public.categories as category_row
  where category_row.id = new.category_id
    and category_row.user_id = new.user_id
    and category_row.type = new.category_type;

  if not found then
    raise exception using
      errcode = '23503',
      message = 'CATEGORY_BUDGET_CATEGORY_NOT_FOUND';
  end if;

  if category_is_archived then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_BUDGET_CATEGORY_ARCHIVED';
  end if;

  return new;
end;
$$;

create trigger category_budgets_validate_before_write
before insert or update or delete on public.category_budgets
for each row execute function private.validate_category_budget();

revoke all on table public.category_budgets from public, anon;
revoke all on sequence public.category_budgets_id_seq from public, anon;
grant select, insert, update, delete on table public.category_budgets to authenticated;
grant usage, select on sequence public.category_budgets_id_seq to authenticated;

revoke all on function private.validate_category_budget() from public, anon, authenticated;
