create or replace function public.get_financial_report(
  start_date date,
  end_date date
)
returns table (
  section text,
  currency text,
  metric text,
  category_id bigint,
  category_name text,
  month_start date,
  amount text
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
      message = 'FINANCIAL_REPORT_DATES_REQUIRED';
  end if;

  if start_date > end_date then
    raise exception using
      errcode = '22023',
      message = 'FINANCIAL_REPORT_RANGE_INVALID';
  end if;

  if end_date > current_date then
    raise exception using
      errcode = '22023',
      message = 'FINANCIAL_REPORT_DATE_IN_FUTURE';
  end if;

  return query
  with base_movements as (
    select
      movement.type as movement_type,
      movement.amount,
      movement.occurred_on,
      account.currency,
      movement.category_id,
      category.name as category_name
    from public.movements as movement
    join public.accounts as account
      on account.id = movement.account_id
      and account.user_id = movement.user_id
    join public.categories as category
      on category.id = movement.category_id
      and category.user_id = movement.user_id
      and category.type = movement.type
    where movement.user_id = (select auth.uid())
      and movement.occurred_on between start_date and end_date
  ),
  currencies_with_activity as (
    select distinct base.currency
    from base_movements as base
  ),
  months as (
    select generate_series(
      date_trunc('month', start_date)::date,
      date_trunc('month', end_date)::date,
      '1 month'::interval
    )::date as month_start
  ),
  summary_totals as (
    select
      base.currency,
      coalesce(sum(base.amount) filter (where base.movement_type = 'income'), 0::numeric) as income,
      coalesce(sum(base.amount) filter (where base.movement_type = 'expense'), 0::numeric) as expense
    from base_movements as base
    group by base.currency
  ),
  category_totals as (
    select
      base.currency,
      base.movement_type,
      base.category_id,
      base.category_name,
      sum(base.amount) as amount
    from base_movements as base
    group by
      base.currency,
      base.movement_type,
      base.category_id,
      base.category_name
  ),
  monthly_totals as (
    select
      currency.currency,
      month.month_start,
      coalesce(sum(base.amount) filter (where base.movement_type = 'income'), 0::numeric) as income,
      coalesce(sum(base.amount) filter (where base.movement_type = 'expense'), 0::numeric) as expense
    from currencies_with_activity as currency
    cross join months as month
    left join base_movements as base
      on base.currency = currency.currency
      and base.occurred_on >= month.month_start
      and base.occurred_on < (month.month_start + interval '1 month')::date
    group by currency.currency, month.month_start
  ),
  report_rows as (
    select
      'summary'::text as report_section,
      summary.currency,
      'income'::text as report_metric,
      null::bigint as report_category_id,
      null::text as report_category_name,
      null::date as report_month_start,
      summary.income as report_amount
    from summary_totals as summary

    union all

    select
      'summary',
      summary.currency,
      'expense',
      null,
      null,
      null,
      summary.expense
    from summary_totals as summary

    union all

    select
      'summary',
      summary.currency,
      'net',
      null,
      null,
      null,
      summary.income - summary.expense
    from summary_totals as summary

    union all

    select
      'category',
      category.currency,
      category.movement_type,
      category.category_id,
      category.category_name,
      null,
      category.amount
    from category_totals as category

    union all

    select
      'monthly',
      monthly.currency,
      'income',
      null,
      null,
      monthly.month_start,
      monthly.income
    from monthly_totals as monthly

    union all

    select
      'monthly',
      monthly.currency,
      'expense',
      null,
      null,
      monthly.month_start,
      monthly.expense
    from monthly_totals as monthly

    union all

    select
      'monthly',
      monthly.currency,
      'net',
      null,
      null,
      monthly.month_start,
      monthly.income - monthly.expense
    from monthly_totals as monthly
  )
  select
    rows.report_section,
    rows.currency,
    rows.report_metric,
    rows.report_category_id,
    rows.report_category_name,
    rows.report_month_start,
    to_char(rows.report_amount, 'FM999999999999999999999999999999990.00')
  from report_rows as rows
  order by
    case rows.report_section
      when 'summary' then 1
      when 'category' then 2
      else 3
    end,
    rows.currency,
    rows.report_month_start nulls first,
    rows.report_metric,
    rows.report_amount desc,
    rows.report_category_name nulls first;
end;
$$;

revoke all on function public.get_financial_report(date, date) from public, anon;
grant execute on function public.get_financial_report(date, date) to authenticated;
