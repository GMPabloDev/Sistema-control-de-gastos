create or replace function public.get_budget_progress(
  start_date date,
  end_date date,
  prorate_partial_months boolean
)
returns table (
  category_id bigint,
  category_name text,
  currency text,
  budget_amount text,
  spent_amount text,
  budgeted_months integer,
  period_months integer,
  coverage_complete boolean
)
language plpgsql
stable
security invoker
set search_path = ''
as $$
begin
  if start_date is null or end_date is null then
    raise exception using
      errcode = '22023',
      message = 'CATEGORY_BUDGET_PROGRESS_DATES_REQUIRED';
  end if;

  if start_date > end_date then
    raise exception using
      errcode = '22023',
      message = 'CATEGORY_BUDGET_PROGRESS_RANGE_INVALID';
  end if;

  return query
  with months as (
    select generate_series(
      date_trunc('month', start_date)::date,
      date_trunc('month', end_date)::date,
      '1 month'::interval
    )::date as month_start
  ),
  period as (
    select count(*)::integer as period_months
    from months
  ),
  budget_rows as (
    select
      budget.user_id,
      budget.category_id,
      category.name as category_name,
      budget.currency,
      budget.month_start,
      case
        when prorate_partial_months then round(
          budget.amount
          * (
            least(
              end_date,
              (budget.month_start + interval '1 month' - interval '1 day')::date
            )
            - greatest(start_date, budget.month_start)
            + 1
          )::numeric
          / extract(
            day from (budget.month_start + interval '1 month' - interval '1 day')
          ),
          2
        )
        else budget.amount
      end as budget_amount
    from public.category_budgets as budget
    join public.categories as category
      on category.id = budget.category_id
      and category.user_id = budget.user_id
      and category.type = budget.category_type
    join months
      on months.month_start = budget.month_start
    where budget.user_id = (select auth.uid())
  ),
  budget_progress as (
    select
      budget_row.user_id,
      budget_row.category_id,
      budget_row.category_name,
      budget_row.currency,
      sum(budget_row.budget_amount) as budget_amount,
      count(*)::integer as budgeted_months
    from budget_rows as budget_row
    group by
      budget_row.user_id,
      budget_row.category_id,
      budget_row.category_name,
      budget_row.currency
  ),
  spent as (
    select
      movement.user_id,
      movement.category_id,
      account.currency,
      sum(movement.amount) as spent_amount
    from public.movements as movement
    join public.accounts as account
      on account.id = movement.account_id
      and account.user_id = movement.user_id
    where movement.user_id = (select auth.uid())
      and movement.type = 'expense'
      and movement.occurred_on between start_date and end_date
    group by
      movement.user_id,
      movement.category_id,
      account.currency
  )
  select
    progress.category_id,
    progress.category_name,
    progress.currency,
    to_char(
      progress.budget_amount,
      'FM999999999999999999999999999999990.00'
    ),
    to_char(
      coalesce(spent.spent_amount, 0::numeric),
      'FM999999999999999999999999999999990.00'
    ),
    progress.budgeted_months,
    period.period_months,
    progress.budgeted_months = period.period_months
  from budget_progress as progress
  cross join period
  left join spent
    on spent.user_id = progress.user_id
    and spent.category_id = progress.category_id
    and spent.currency = progress.currency
  order by
    progress.currency,
    progress.category_name,
    progress.category_id;
end;
$$;

revoke all on function public.get_budget_progress(date, date, boolean) from public, anon;
grant execute on function public.get_budget_progress(date, date, boolean) to authenticated;
