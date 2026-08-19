create or replace function private.protect_category_usage()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE'
    and old.type is distinct from new.type
    and exists (
      select 1
      from public.movements as movement
      where movement.category_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_HAS_MOVEMENTS';
  end if;

  if tg_op = 'UPDATE'
    and old.type is distinct from new.type
    and exists (
      select 1
      from public.category_budgets as category_budget
      where category_budget.category_id = old.id
        and category_budget.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_HAS_BUDGETS';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.movements as movement
      where movement.category_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'CATEGORY_HAS_MOVEMENTS';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.category_budgets as category_budget
      where category_budget.category_id = old.id
        and category_budget.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'CATEGORY_HAS_BUDGETS';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create or replace view public.category_usage
with (security_invoker = true)
as
select
  category.id,
  category.user_id,
  category.name,
  category.type,
  category.is_archived,
  category.created_at,
  count(distinct movement.id)::bigint as movement_count,
  count(distinct category_budget.id)::bigint as budget_count
from public.categories as category
left join public.movements as movement
  on movement.category_id = category.id
  and movement.user_id = category.user_id
left join public.category_budgets as category_budget
  on category_budget.category_id = category.id
  and category_budget.user_id = category.user_id
group by
  category.id,
  category.user_id,
  category.name,
  category.type,
  category.is_archived,
  category.created_at;

create or replace function public.reset_app_data()
returns void
language sql
security definer
set search_path = public
as $$
  truncate table
    public.movements,
    public.transfers,
    public.payment_channels,
    public.category_budgets,
    public.categories,
    public.accounts
    restart identity;
$$;

revoke all on function private.protect_category_usage() from public, anon, authenticated;
