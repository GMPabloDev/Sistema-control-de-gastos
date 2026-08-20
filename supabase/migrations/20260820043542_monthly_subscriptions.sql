create extension if not exists pg_cron with schema extensions;

create table public.subscriptions (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name text not null,
  account_id bigint not null,
  category_id bigint not null,
  category_type text not null default 'expense',
  payment_channel_id bigint null,
  amount numeric(14, 2) not null,
  billing_day smallint not null,
  first_charge_on date not null,
  next_charge_on date null,
  cancelled_at timestamptz null,
  created_at timestamptz not null default now(),
  constraint subscriptions_id_user_key unique (id, user_id),
  constraint subscriptions_name_check check (
    name = btrim(name) and char_length(name) between 1 and 100
  ),
  constraint subscriptions_category_type_check check (category_type = 'expense'),
  constraint subscriptions_amount_check check (amount > 0),
  constraint subscriptions_billing_day_check check (billing_day between 1 and 31),
  constraint subscriptions_account_user_fkey
    foreign key (account_id, user_id)
    references public.accounts (id, user_id)
    on delete restrict,
  constraint subscriptions_category_user_type_fkey
    foreign key (category_id, user_id, category_type)
    references public.categories (id, user_id, type)
    on delete restrict,
  constraint subscriptions_payment_channel_user_account_fkey
    foreign key (payment_channel_id, user_id, account_id)
    references public.payment_channels (id, user_id, account_id)
    on delete restrict
);

create index subscriptions_user_cancelled_next_idx
  on public.subscriptions (user_id, cancelled_at, next_charge_on);

create index subscriptions_account_user_idx
  on public.subscriptions (account_id, user_id);

create index subscriptions_category_user_type_idx
  on public.subscriptions (category_id, user_id, category_type);

create index subscriptions_payment_channel_user_idx
  on public.subscriptions (payment_channel_id, user_id)
  where payment_channel_id is not null;

create table public.subscription_periods (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  subscription_id bigint not null,
  period_month date not null,
  due_on date not null,
  status text not null,
  snapshot_name text not null,
  snapshot_account_id bigint not null,
  snapshot_category_id bigint not null,
  snapshot_category_type text not null default 'expense',
  snapshot_payment_channel_id bigint null,
  snapshot_amount numeric(14, 2) not null,
  attempt_count integer not null default 1,
  failure_code text null,
  last_attempted_at timestamptz not null,
  generated_at timestamptz null,
  resolved_at timestamptz null,
  created_at timestamptz not null default now(),
  constraint subscription_periods_id_user_key unique (id, user_id),
  constraint subscription_periods_subscription_user_fkey
    foreign key (subscription_id, user_id)
    references public.subscriptions (id, user_id)
    on delete cascade,
  constraint subscription_periods_month_check check (extract(day from period_month) = 1),
  constraint subscription_periods_status_check check (status in ('generated', 'failed', 'skipped')),
  constraint subscription_periods_snapshot_category_type_check check (snapshot_category_type = 'expense'),
  constraint subscription_periods_snapshot_amount_check check (snapshot_amount > 0),
  constraint subscription_periods_attempt_count_check check (attempt_count > 0),
  constraint subscription_periods_failure_code_check check (
    failure_code is null or char_length(failure_code) <= 255
  ),
  constraint subscription_periods_subscription_month_key unique (subscription_id, period_month)
);

create index subscription_periods_user_due_idx
  on public.subscription_periods (user_id, due_on, id);

create index subscription_periods_subscription_month_idx
  on public.subscription_periods (subscription_id, period_month desc);

create index subscription_periods_open_failures_idx
  on public.subscription_periods (user_id, status, due_on)
  where status = 'failed';

alter table public.subscriptions enable row level security;
alter table public.subscription_periods enable row level security;

create policy "subscriptions_select_own"
  on public.subscriptions
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "subscriptions_insert_own"
  on public.subscriptions
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "subscriptions_update_own"
  on public.subscriptions
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "subscriptions_delete_own"
  on public.subscriptions
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "subscription_periods_select_own"
  on public.subscription_periods
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

alter table public.movements
  add column subscription_period_id bigint null;

alter table public.movements
  add constraint movements_subscription_period_user_fkey
  foreign key (subscription_period_id, user_id)
  references public.subscription_periods (id, user_id)
  on delete restrict;

create unique index movements_subscription_period_unique_idx
  on public.movements (subscription_period_id, user_id)
  where subscription_period_id is not null;

create index subscription_periods_account_snapshot_idx
  on public.subscription_periods (snapshot_account_id, user_id);

create index subscription_periods_category_snapshot_idx
  on public.subscription_periods (snapshot_category_id, user_id, snapshot_category_type);

create index subscription_periods_payment_channel_snapshot_idx
  on public.subscription_periods (snapshot_payment_channel_id, user_id)
  where snapshot_payment_channel_id is not null;

create or replace function private.current_lima_date()
returns date
language sql
volatile
set search_path = ''
as $$
  select (clock_timestamp() at time zone 'America/Lima')::date;
$$;

create or replace function private.subscription_due_on(
  target_month date,
  target_billing_day smallint
)
returns date
language plpgsql
immutable
set search_path = ''
as $$
declare
  month_start date := date_trunc('month', target_month)::date;
  month_end date := (date_trunc('month', target_month) + interval '1 month - 1 day')::date;
begin
  return make_date(
    extract(year from month_start)::integer,
    extract(month from month_start)::integer,
    least(target_billing_day, extract(day from month_end)::integer)
  );
end;
$$;

create or replace function private.validate_subscription()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  lima_today date := private.current_lima_date();
  account_is_archived boolean;
  category_is_archived boolean;
  payment_channel_is_archived boolean;
  payment_channel_account_id bigint;
  has_periods boolean;
  requested_next_charge date;
  internal_write boolean := current_setting('cashpt.subscription_processing', true) = 'on';
begin
  if new.name <> btrim(new.name) or char_length(new.name) not between 1 and 100 then
    raise exception using
      errcode = '22023',
      message = 'SUBSCRIPTION_NAME_INVALID';
  end if;

  if new.first_charge_on < lima_today then
    raise exception using
      errcode = '22023',
      message = 'SUBSCRIPTION_FIRST_DATE_IN_PAST';
  end if;

  if tg_op = 'INSERT' then
    if new.billing_day <> extract(day from new.first_charge_on)::smallint then
      raise exception using
        errcode = '22023',
        message = 'SUBSCRIPTION_BILLING_DAY_MISMATCH';
    end if;

    new.next_charge_on := new.first_charge_on;
  else
    requested_next_charge := new.next_charge_on;

    if old.user_id is distinct from new.user_id then
      raise exception using
        errcode = '42501',
        message = 'SUBSCRIPTION_OWNER_IMMUTABLE';
    end if;

    if old.cancelled_at is not null then
      if new.cancelled_at is null then
        raise exception using
          errcode = '23514',
          message = 'SUBSCRIPTION_CANCELLED';
      end if;

      if old.cancelled_at is distinct from new.cancelled_at then
        raise exception using
          errcode = '23514',
          message = 'SUBSCRIPTION_CANCELLED';
      end if;

      if old.name is distinct from new.name
        or old.account_id is distinct from new.account_id
        or old.category_id is distinct from new.category_id
        or old.category_type is distinct from new.category_type
        or old.payment_channel_id is distinct from new.payment_channel_id
        or old.amount is distinct from new.amount
        or old.billing_day is distinct from new.billing_day
        or old.first_charge_on is distinct from new.first_charge_on
        or old.next_charge_on is distinct from new.next_charge_on then
        raise exception using
          errcode = '23514',
          message = 'SUBSCRIPTION_CANCELLED';
      end if;

      return new;
    end if;

    select exists (
      select 1
      from public.subscription_periods as period
      where period.subscription_id = old.id
        and period.user_id = old.user_id
    )
      into has_periods;

    if new.first_charge_on is distinct from old.first_charge_on and has_periods then
      raise exception using
        errcode = '23514',
        message = 'SUBSCRIPTION_HAS_PERIODS';
    end if;

    if new.next_charge_on is distinct from old.next_charge_on
      and not internal_write
      and not (new.cancelled_at is not null and old.cancelled_at is null)
      and not (
        not has_periods
        and (
          new.first_charge_on is distinct from old.first_charge_on
          or new.billing_day is distinct from old.billing_day
        )
      ) then
      raise exception using
        errcode = '42501',
        message = 'SUBSCRIPTION_NEXT_CHARGE_PROTECTED';
    end if;

    if new.cancelled_at is not null and old.cancelled_at is null then
      new.next_charge_on := null;
    elsif new.first_charge_on is distinct from old.first_charge_on then
      new.next_charge_on := new.first_charge_on;
    elsif new.billing_day is distinct from old.billing_day and new.next_charge_on is not null then
      new.next_charge_on := private.subscription_due_on(
        date_trunc('month', new.next_charge_on)::date,
        new.billing_day
      );

      if new.next_charge_on <= lima_today then
        new.next_charge_on := private.subscription_due_on(
          (date_trunc('month', new.next_charge_on) + interval '1 month')::date,
          new.billing_day
        );
      end if;
    elsif internal_write then
      new.next_charge_on := requested_next_charge;
    end if;
  end if;

  if tg_op = 'INSERT'
    or (
      new.cancelled_at is null
      and (
        old.account_id is distinct from new.account_id
        or old.category_id is distinct from new.category_id
        or old.category_type is distinct from new.category_type
        or old.payment_channel_id is distinct from new.payment_channel_id
      )
    ) then
    select account_row.is_archived
      into account_is_archived
    from public.accounts as account_row
    where account_row.id = new.account_id
      and account_row.user_id = new.user_id;

    if not found then
      raise exception using
        errcode = '23503',
        message = 'SUBSCRIPTION_ACCOUNT_NOT_FOUND';
    end if;

    if account_is_archived then
      raise exception using
        errcode = '23514',
        message = 'SUBSCRIPTION_ACCOUNT_ARCHIVED';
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
        message = 'SUBSCRIPTION_CATEGORY_NOT_FOUND';
    end if;

    if category_is_archived then
      raise exception using
        errcode = '23514',
        message = 'SUBSCRIPTION_CATEGORY_ARCHIVED';
    end if;

    if new.payment_channel_id is not null then
      select channel.account_id, channel.is_archived
        into payment_channel_account_id, payment_channel_is_archived
      from public.payment_channels as channel
      where channel.id = new.payment_channel_id
        and channel.user_id = new.user_id;

      if not found then
        raise exception using
          errcode = '23503',
          message = 'SUBSCRIPTION_PAYMENT_CHANNEL_NOT_FOUND';
      end if;

      if payment_channel_account_id <> new.account_id then
        raise exception using
          errcode = '23514',
          message = 'SUBSCRIPTION_PAYMENT_CHANNEL_ACCOUNT_MISMATCH';
      end if;

      if payment_channel_is_archived then
        raise exception using
          errcode = '23514',
          message = 'SUBSCRIPTION_PAYMENT_CHANNEL_ARCHIVED';
      end if;
    end if;
  end if;

  return new;
end;
$$;

create or replace function private.validate_movement_subscription_period()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'INSERT'
    and new.subscription_period_id is not null
    and current_setting('cashpt.subscription_processing', true) <> 'on' then
    raise exception using
      errcode = '42501',
      message = 'MOVEMENT_SUBSCRIPTION_PERIOD_PROTECTED';
  end if;

  if tg_op = 'UPDATE'
    and old.subscription_period_id is distinct from new.subscription_period_id
    and current_setting('cashpt.subscription_processing', true) <> 'on' then
    raise exception using
      errcode = '42501',
      message = 'MOVEMENT_SUBSCRIPTION_PERIOD_PROTECTED';
  end if;

  return new;
end;
$$;

create or replace function private.validate_movement()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  affected_account_ids bigint[];
  target_account_id bigint;
  opening_balance numeric;
  account_balance numeric;
  account_is_archived boolean;
  category_is_archived boolean;
  payment_channel_account_id bigint;
  payment_channel_is_archived boolean;
  account_count integer;
  movement_user_id uuid;
  lima_today date := private.current_lima_date();
begin
  if tg_op = 'DELETE' then
    movement_user_id := old.user_id;
  else
    movement_user_id := new.user_id;
  end if;

  if tg_op <> 'DELETE' and new.occurred_on > lima_today then
    raise exception using
      errcode = '22023',
      message = 'MOVEMENT_DATE_IN_FUTURE';
  end if;

  if tg_op <> 'DELETE' and new.payment_channel_id is not null then
    select channel.account_id, channel.is_archived
      into payment_channel_account_id, payment_channel_is_archived
    from public.payment_channels as channel
    where channel.id = new.payment_channel_id
      and channel.user_id = new.user_id;

    if not found then
      raise exception using
        errcode = '23503',
        message = 'MOVEMENT_PAYMENT_CHANNEL_NOT_FOUND';
    end if;

    if (tg_op = 'INSERT' or old.payment_channel_id is distinct from new.payment_channel_id)
      and payment_channel_is_archived then
      raise exception using
        errcode = '23514',
        message = 'MOVEMENT_PAYMENT_CHANNEL_ARCHIVED';
    end if;

    new.account_id := payment_channel_account_id;
  end if;

  if tg_op = 'INSERT' then
    affected_account_ids := array[new.account_id];
  elsif tg_op = 'UPDATE' then
    affected_account_ids := array[old.account_id, new.account_id];
  else
    affected_account_ids := array[old.account_id];
  end if;

  select array_agg(account_id order by account_id)
    into affected_account_ids
  from (
    select distinct unnest(affected_account_ids) as account_id
  ) as affected_accounts;

  select count(*)
    into account_count
  from public.accounts as account_row
  where account_row.id = any(affected_account_ids);

  if account_count <> cardinality(affected_account_ids) then
    raise exception using
      errcode = '23503',
      message = 'MOVEMENT_ACCOUNT_NOT_FOUND';
  end if;

  perform account_row.id
  from public.accounts as account_row
  where account_row.id = any(affected_account_ids)
  order by account_row.id
  for update;

  if tg_op in ('INSERT', 'UPDATE') then
    if tg_op = 'INSERT' or old.account_id is distinct from new.account_id then
      select account_row.is_archived
        into account_is_archived
      from public.accounts as account_row
      where account_row.id = new.account_id;

      if account_is_archived then
        raise exception using
          errcode = '23514',
          message = 'MOVEMENT_ACCOUNT_ARCHIVED';
      end if;
    end if;

    if tg_op = 'INSERT'
      or old.category_id is distinct from new.category_id
      or old.type is distinct from new.type then
      select category_row.is_archived
        into category_is_archived
      from public.categories as category_row
      where category_row.id = new.category_id
        and category_row.user_id = new.user_id
        and category_row.type = new.type;

      if not found then
        raise exception using
          errcode = '23503',
          message = 'MOVEMENT_CATEGORY_NOT_FOUND';
      end if;

      if category_is_archived then
        raise exception using
          errcode = '23514',
          message = 'MOVEMENT_CATEGORY_ARCHIVED';
      end if;
    end if;
  end if;

  foreach target_account_id in array affected_account_ids loop
    select account_row.opening_balance
      into opening_balance
    from public.accounts as account_row
    where account_row.id = target_account_id;

    select opening_balance + coalesce(
      sum(case when movement.type = 'income' then movement.amount else -movement.amount end),
      0::numeric
    )
      into account_balance
    from public.movements as movement
    where movement.account_id = target_account_id;

    account_balance := account_balance + coalesce(
      (
        select sum(
          case
            when transfer.source_account_id = target_account_id then -transfer.amount
            else transfer.amount
          end
        )
        from public.transfers as transfer
        where transfer.user_id = movement_user_id
          and (
            transfer.source_account_id = target_account_id
            or transfer.destination_account_id = target_account_id
          )
      ),
      0::numeric
    );

    if tg_op = 'INSERT' then
      if target_account_id = new.account_id then
        account_balance := account_balance
          + case when new.type = 'income' then new.amount else -new.amount end;
      end if;
    elsif tg_op = 'UPDATE' then
      if target_account_id = old.account_id then
        account_balance := account_balance
          - case when old.type = 'income' then old.amount else -old.amount end;
      end if;
      if target_account_id = new.account_id then
        account_balance := account_balance
          + case when new.type = 'income' then new.amount else -new.amount end;
      end if;
    elsif target_account_id = old.account_id then
      account_balance := account_balance
        - case when old.type = 'income' then old.amount else -old.amount end;
    end if;

    if account_balance < 0 then
      raise exception using
        errcode = '23514',
        message = 'ACCOUNT_BALANCE_NEGATIVE';
    end if;
  end loop;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create or replace function private.protect_account_financial_base()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE'
    and old.is_archived = false
    and new.is_archived = true
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.account_id = old.id
        and subscription.user_id = old.user_id
        and subscription.cancelled_at is null
    ) then
    raise exception using
      errcode = '23514',
      message = 'ACCOUNT_HAS_ACTIVE_SUBSCRIPTIONS';
  end if;

  if tg_op = 'UPDATE'
    and (old.type is distinct from new.type
      or old.currency is distinct from new.currency
      or old.opening_balance is distinct from new.opening_balance)
    and (
      exists (
        select 1
        from public.movements as movement
        where movement.account_id = old.id
          and movement.user_id = old.user_id
      )
      or exists (
        select 1
        from public.transfers as transfer
        where transfer.user_id = old.user_id
          and (
            transfer.source_account_id = old.id
            or transfer.destination_account_id = old.id
          )
      )
      or exists (
        select 1
        from public.subscriptions as subscription
        where subscription.account_id = old.id
          and subscription.user_id = old.user_id
      )
    ) then
    raise exception using
      errcode = '23514',
      message = 'ACCOUNT_HAS_FINANCIAL_HISTORY';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.payment_channels as channel
      where channel.account_id = old.id
        and channel.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'ACCOUNT_HAS_PAYMENT_CHANNELS';
  end if;

  if tg_op = 'DELETE'
    and (
      exists (
        select 1
        from public.movements as movement
        where movement.account_id = old.id
          and movement.user_id = old.user_id
      )
      or exists (
        select 1
        from public.transfers as transfer
        where transfer.user_id = old.user_id
          and (
            transfer.source_account_id = old.id
            or transfer.destination_account_id = old.id
          )
      )
      or exists (
        select 1
        from public.subscriptions as subscription
        where subscription.account_id = old.id
          and subscription.user_id = old.user_id
      )
    ) then
    raise exception using
      errcode = '23503',
      message = 'ACCOUNT_HAS_FINANCIAL_HISTORY';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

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

  if tg_op = 'UPDATE'
    and old.type is distinct from new.type
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.category_id = old.id
        and subscription.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_HAS_SUBSCRIPTIONS';
  end if;

  if tg_op = 'UPDATE'
    and old.is_archived = false
    and new.is_archived = true
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.category_id = old.id
        and subscription.user_id = old.user_id
        and subscription.cancelled_at is null
    ) then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_HAS_ACTIVE_SUBSCRIPTIONS';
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

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.category_id = old.id
        and subscription.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'CATEGORY_HAS_SUBSCRIPTIONS';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create or replace function private.protect_payment_channel_usage()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE'
    and old.account_id is distinct from new.account_id
    and exists (
      select 1
      from public.movements as movement
      where movement.payment_channel_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_CHANNEL_HAS_MOVEMENTS';
  end if;

  if tg_op = 'UPDATE'
    and old.account_id is distinct from new.account_id
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.payment_channel_id = old.id
        and subscription.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_CHANNEL_HAS_SUBSCRIPTIONS';
  end if;

  if tg_op = 'UPDATE'
    and old.is_archived = false
    and new.is_archived = true
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.payment_channel_id = old.id
        and subscription.user_id = old.user_id
        and subscription.cancelled_at is null
    ) then
    raise exception using
      errcode = '23514',
      message = 'PAYMENT_CHANNEL_HAS_ACTIVE_SUBSCRIPTIONS';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.movements as movement
      where movement.payment_channel_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'PAYMENT_CHANNEL_HAS_MOVEMENTS';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.subscriptions as subscription
      where subscription.payment_channel_id = old.id
        and subscription.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'PAYMENT_CHANNEL_HAS_SUBSCRIPTIONS';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create or replace function private.protect_subscription_usage()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.subscription_periods as period
      where period.subscription_id = old.id
        and period.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'SUBSCRIPTION_HAS_PERIODS';
  end if;

  return old;
end;
$$;

create or replace function private.advance_subscription_next_charge(
  target_subscription_id bigint,
  current_due_on date
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform set_config('cashpt.subscription_processing', 'on', true);

  update public.subscriptions as subscription
  set next_charge_on = private.subscription_due_on(
    (date_trunc('month', current_due_on) + interval '1 month')::date,
    subscription.billing_day
  )
  where subscription.id = target_subscription_id
    and subscription.next_charge_on = current_due_on
    and subscription.cancelled_at is null;

  perform set_config('cashpt.subscription_processing', 'off', true);
end;
$$;

create or replace function private.try_generate_subscription_period(
  target_period_id bigint,
  is_retry boolean,
  advance_subscription boolean
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  period_row record;
  returned_sqlstate text;
  returned_message text;
begin
  select period.*
    into period_row
  from public.subscription_periods as period
  where period.id = target_period_id
  for update;

  if not found then
    return;
  end if;

  perform set_config('cashpt.subscription_processing', 'on', true);

  begin
    insert into public.movements (
      user_id,
      account_id,
      type,
      category_id,
      payment_channel_id,
      amount,
      occurred_on,
      description,
      subscription_period_id
    ) values (
      period_row.user_id,
      period_row.snapshot_account_id,
      'expense',
      period_row.snapshot_category_id,
      period_row.snapshot_payment_channel_id,
      period_row.snapshot_amount,
      period_row.due_on,
      period_row.snapshot_name,
      period_row.id
    )
    on conflict (subscription_period_id, user_id)
      where subscription_period_id is not null
    do nothing;

    update public.subscription_periods
    set status = 'generated',
        attempt_count = attempt_count + case when is_retry then 1 else 0 end,
        failure_code = null,
        last_attempted_at = now(),
        generated_at = coalesce(generated_at, now()),
        resolved_at = now()
    where id = period_row.id;
  exception when others then
    get stacked diagnostics
      returned_sqlstate = returned_sqlstate,
      returned_message = message_text;

    update public.subscription_periods
    set status = 'failed',
        attempt_count = attempt_count + case when is_retry then 1 else 0 end,
        failure_code = left(returned_sqlstate || ':' || returned_message, 255),
        last_attempted_at = now(),
        resolved_at = null
    where id = period_row.id;
  end;

  if advance_subscription then
    perform private.advance_subscription_next_charge(period_row.subscription_id, period_row.due_on);
  end if;

  perform set_config('cashpt.subscription_processing', 'off', true);
end;
$$;

create or replace function private.process_subscription_due(target_subscription_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  subscription_row record;
  period_id bigint;
  period_inserted boolean;
  period_month date;
begin
  select subscription.*
    into subscription_row
  from public.subscriptions as subscription
  where subscription.id = target_subscription_id
  for update;

  if not found
    or subscription_row.cancelled_at is not null
    or subscription_row.next_charge_on is null
    or subscription_row.next_charge_on > private.current_lima_date() then
    return;
  end if;

  period_month := date_trunc('month', subscription_row.next_charge_on)::date;

  insert into public.subscription_periods (
    user_id,
    subscription_id,
    period_month,
    due_on,
    status,
    snapshot_name,
    snapshot_account_id,
    snapshot_category_id,
    snapshot_category_type,
    snapshot_payment_channel_id,
    snapshot_amount,
    failure_code,
    last_attempted_at
  ) values (
    subscription_row.user_id,
    subscription_row.id,
    period_month,
    subscription_row.next_charge_on,
    'failed',
    subscription_row.name,
    subscription_row.account_id,
    subscription_row.category_id,
    subscription_row.category_type,
    subscription_row.payment_channel_id,
    subscription_row.amount,
    'PROCESSING',
    now()
  )
  on conflict (subscription_id, period_month) do nothing
  returning id into period_id;

  period_inserted := period_id is not null;

  if period_inserted then
    perform private.try_generate_subscription_period(period_id, false, true);
  else
    perform private.advance_subscription_next_charge(
      subscription_row.id,
      subscription_row.next_charge_on
    );
  end if;
end;
$$;

create or replace function private.process_due_subscriptions()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_subscription_id bigint;
begin
  loop
    target_subscription_id := null;

    select subscription.id
      into target_subscription_id
    from public.subscriptions as subscription
    where subscription.cancelled_at is null
      and subscription.next_charge_on is not null
      and subscription.next_charge_on <= private.current_lima_date()
    order by subscription.next_charge_on, subscription.id
    limit 1
    for update skip locked;

    exit when target_subscription_id is null;

    begin
      perform private.process_subscription_due(target_subscription_id);
    exception when others then
      raise warning 'Subscription % could not be processed: %', target_subscription_id, sqlerrm;
    end;
  end loop;
end;
$$;

create or replace function private.process_subscription_after_write()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.cancelled_at is null
    and new.first_charge_on = private.current_lima_date()
    and not exists (
      select 1
      from public.subscription_periods as period
      where period.subscription_id = new.id
    ) then
    perform private.process_subscription_due(new.id);
  end if;

  return new;
end;
$$;

create or replace function private.retry_subscription_period(target_period_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  period_status text;
  period_user_id uuid;
begin
  select period.status, period.user_id
    into period_status, period_user_id
  from public.subscription_periods as period
  where period.id = target_period_id
  for update;

  if not found or period_user_id is distinct from auth.uid() then
    raise exception using
      errcode = '42501',
      message = 'SUBSCRIPTION_PERIOD_NOT_FOUND';
  end if;

  if period_status <> 'failed' then
    raise exception using
      errcode = '23514',
      message = 'SUBSCRIPTION_PERIOD_NOT_FAILED';
  end if;

  perform private.try_generate_subscription_period(target_period_id, true, false);
end;
$$;

create or replace function private.skip_subscription_period(target_period_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  period_status text;
  period_user_id uuid;
begin
  select period.status, period.user_id
    into period_status, period_user_id
  from public.subscription_periods as period
  where period.id = target_period_id
  for update;

  if not found or period_user_id is distinct from auth.uid() then
    raise exception using
      errcode = '42501',
      message = 'SUBSCRIPTION_PERIOD_NOT_FOUND';
  end if;

  if period_status <> 'failed' then
    raise exception using
      errcode = '23514',
      message = 'SUBSCRIPTION_PERIOD_NOT_FAILED';
  end if;

  update public.subscription_periods
  set status = 'skipped',
      failure_code = null,
      resolved_at = now()
  where id = target_period_id;
end;
$$;

create or replace function public.retry_subscription_period(target_period_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception using
      errcode = '42501',
      message = 'SUBSCRIPTION_SESSION_REQUIRED';
  end if;

  perform private.retry_subscription_period(target_period_id);
end;
$$;

create or replace function public.skip_subscription_period(target_period_id bigint)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception using
      errcode = '42501',
      message = 'SUBSCRIPTION_SESSION_REQUIRED';
  end if;

  perform private.skip_subscription_period(target_period_id);
end;
$$;

create or replace function public.get_upcoming_subscriptions(window_days integer default 30)
returns table (
  subscription_id bigint,
  period_id bigint,
  name text,
  due_on date,
  amount numeric(14, 2),
  currency text,
  account_name text,
  status text,
  failure_code text
)
language sql
security invoker
stable
set search_path = ''
as $$
  with bounds as (
    select
      (now() at time zone 'America/Lima')::date as start_on,
      (now() at time zone 'America/Lima')::date + window_days as end_on
  )
  select
    subscription.id,
    null::bigint,
    subscription.name,
    subscription.next_charge_on,
    subscription.amount,
    account.currency,
    account.name,
    'upcoming'::text,
    null::text
  from public.subscriptions as subscription
  join public.accounts as account
    on account.id = subscription.account_id
    and account.user_id = subscription.user_id
  cross join bounds
  where subscription.user_id = auth.uid()
    and subscription.cancelled_at is null
    and subscription.next_charge_on between bounds.start_on and bounds.end_on
  union all
  select
    subscription.id,
    period.id,
    subscription.name,
    period.due_on,
    period.snapshot_amount,
    account.currency,
    account.name,
    period.status,
    period.failure_code
  from public.subscription_periods as period
  join public.subscriptions as subscription
    on subscription.id = period.subscription_id
    and subscription.user_id = period.user_id
  join public.accounts as account
    on account.id = subscription.account_id
    and account.user_id = subscription.user_id
  where period.user_id = auth.uid()
    and period.status = 'failed'
  order by due_on, subscription_id, period_id;
$$;

drop trigger accounts_protect_financial_base_before_update on public.accounts;

create trigger accounts_protect_financial_base_before_update
before update of currency, opening_balance, type, is_archived on public.accounts
for each row execute function private.protect_account_financial_base();

create trigger categories_protect_archive_before_update
before update of is_archived on public.categories
for each row execute function private.protect_category_usage();

create trigger payment_channels_protect_archive_before_update
before update of is_archived on public.payment_channels
for each row execute function private.protect_payment_channel_usage();

create trigger movements_protect_subscription_period_before_write
before insert or update of subscription_period_id on public.movements
for each row execute function private.validate_movement_subscription_period();

create trigger subscriptions_validate_before_write
before insert or update on public.subscriptions
for each row execute function private.validate_subscription();

create trigger subscriptions_protect_usage_before_delete
before delete on public.subscriptions
for each row execute function private.protect_subscription_usage();

create trigger subscriptions_process_after_write
after insert or update of first_charge_on on public.subscriptions
for each row execute function private.process_subscription_after_write();

drop view public.account_balances;

create view public.account_balances
with (security_invoker = true)
as
select
  account.id,
  account.user_id,
  account.name,
  account.type,
  account.currency,
  account.opening_balance,
  account.is_archived,
  account.created_at,
  account.opening_balance
    + coalesce(
      (
        select sum(case when movement.type = 'income' then movement.amount else -movement.amount end)
        from public.movements as movement
        where movement.account_id = account.id
          and movement.user_id = account.user_id
      ),
      0::numeric
    )
    + coalesce(
      (
        select sum(
          case
            when transfer.source_account_id = account.id then -transfer.amount
            else transfer.amount
          end
        )
        from public.transfers as transfer
        where transfer.user_id = account.user_id
          and (
            transfer.source_account_id = account.id
            or transfer.destination_account_id = account.id
          )
      ),
      0::numeric
    ) as current_balance,
  (
    select count(*)::bigint
    from public.movements as movement
    where movement.account_id = account.id
      and movement.user_id = account.user_id
  ) as movement_count,
  (
    select count(*)::bigint
    from public.transfers as transfer
    where transfer.user_id = account.user_id
      and (
        transfer.source_account_id = account.id
        or transfer.destination_account_id = account.id
      )
  ) as transfer_count,
  (
    select count(*)::bigint
    from public.payment_channels as channel
    where channel.account_id = account.id
      and channel.user_id = account.user_id
  ) as payment_channel_count,
  (
    select count(*)::bigint
    from public.subscriptions as subscription
    where subscription.account_id = account.id
      and subscription.user_id = account.user_id
  ) as subscription_count,
  (
    select count(*)::bigint
    from public.subscriptions as subscription
    where subscription.account_id = account.id
      and subscription.user_id = account.user_id
      and subscription.cancelled_at is null
  ) as active_subscription_count
from public.accounts as account;

drop view public.category_usage;

create view public.category_usage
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
  count(distinct category_budget.id)::bigint as budget_count,
  count(distinct subscription.id)::bigint as subscription_count,
  count(distinct subscription.id) filter (where subscription.cancelled_at is null)::bigint
    as active_subscription_count
from public.categories as category
left join public.movements as movement
  on movement.category_id = category.id
  and movement.user_id = category.user_id
left join public.category_budgets as category_budget
  on category_budget.category_id = category.id
  and category_budget.user_id = category.user_id
left join public.subscriptions as subscription
  on subscription.category_id = category.id
  and subscription.user_id = category.user_id
  and subscription.category_type = category.type
group by
  category.id,
  category.user_id,
  category.name,
  category.type,
  category.is_archived,
  category.created_at;

drop view public.payment_channel_usage;

create view public.payment_channel_usage
with (security_invoker = true)
as
select
  channel.id,
  channel.user_id,
  channel.account_id,
  channel.name,
  channel.type,
  channel.is_archived,
  channel.created_at,
  count(distinct movement.id)::bigint as movement_count,
  count(distinct subscription.id)::bigint as subscription_count,
  count(distinct subscription.id) filter (where subscription.cancelled_at is null)::bigint
    as active_subscription_count
from public.payment_channels as channel
left join public.movements as movement
  on movement.payment_channel_id = channel.id
  and movement.user_id = channel.user_id
left join public.subscriptions as subscription
  on subscription.payment_channel_id = channel.id
  and subscription.user_id = channel.user_id
group by
  channel.id,
  channel.user_id,
  channel.account_id,
  channel.name,
  channel.type,
  channel.is_archived,
  channel.created_at;

create or replace function public.reset_app_data()
returns void
language sql
security definer
set search_path = public
as $$
  truncate table
    public.movements,
    public.subscription_periods,
    public.subscriptions,
    public.transfers,
    public.payment_channels,
    public.category_budgets,
    public.categories,
    public.accounts
    restart identity;
$$;

select cron.schedule(
  'cashpt-process-due-subscriptions',
  '5 5 * * *',
  $$select private.process_due_subscriptions();$$
);

revoke all on table public.subscriptions from public, anon;
revoke all on sequence public.subscriptions_id_seq from public, anon;
revoke all on table public.subscription_periods from public, anon;
revoke all on sequence public.subscription_periods_id_seq from public, anon;
revoke all on table public.account_balances from public, anon;
revoke all on table public.category_usage from public, anon;
revoke all on table public.payment_channel_usage from public, anon;

grant select, insert, update, delete on table public.subscriptions to authenticated;
grant usage, select on sequence public.subscriptions_id_seq to authenticated;
grant select on table public.subscription_periods to authenticated;
grant select on table public.account_balances to authenticated;
grant select on table public.category_usage to authenticated;
grant select on table public.payment_channel_usage to authenticated;
grant execute on function public.retry_subscription_period(bigint) to authenticated;
grant execute on function public.skip_subscription_period(bigint) to authenticated;
grant execute on function public.get_upcoming_subscriptions(integer) to authenticated;

revoke all on function public.retry_subscription_period(bigint) from public, anon;
revoke all on function public.skip_subscription_period(bigint) from public, anon;
revoke all on function public.get_upcoming_subscriptions(integer) from public, anon;

revoke all on function public.reset_app_data() from public, anon, authenticated;
grant execute on function public.reset_app_data() to service_role;

revoke all on function private.current_lima_date() from public, anon;
revoke all on function private.subscription_due_on(date, smallint) from public, anon;
grant execute on function private.current_lima_date() to authenticated, service_role;
grant execute on function private.subscription_due_on(date, smallint) to authenticated, service_role;
revoke all on function private.validate_subscription() from public, anon, authenticated;
revoke all on function private.validate_movement_subscription_period() from public, anon, authenticated;
revoke all on function private.validate_movement() from public, anon, authenticated;
revoke all on function private.protect_account_financial_base() from public, anon, authenticated;
revoke all on function private.protect_category_usage() from public, anon, authenticated;
revoke all on function private.protect_payment_channel_usage() from public, anon, authenticated;
revoke all on function private.protect_subscription_usage() from public, anon, authenticated;
revoke all on function private.advance_subscription_next_charge(bigint, date) from public, anon, authenticated;
revoke all on function private.try_generate_subscription_period(bigint, boolean, boolean) from public, anon, authenticated;
revoke all on function private.process_subscription_due(bigint) from public, anon, authenticated;
revoke all on function private.process_due_subscriptions() from public, anon, authenticated;
revoke all on function private.process_subscription_after_write() from public, anon, authenticated;
revoke all on function private.retry_subscription_period(bigint) from public, anon, authenticated;
revoke all on function private.skip_subscription_period(bigint) from public, anon, authenticated;
