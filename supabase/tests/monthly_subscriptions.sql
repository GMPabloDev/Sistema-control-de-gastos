begin;

select plan(21);

select ok(
  to_regclass('public.subscriptions') is not null,
  'subscriptions table exists'
);

select ok(
  to_regclass('public.subscription_periods') is not null,
  'subscription_periods table exists'
);

select ok(
  exists (
    select 1
    from pg_attribute
    where attrelid = 'public.movements'::regclass
      and attname = 'subscription_period_id'
      and not attisdropped
  ),
  'movements stores subscription period provenance'
);

select ok(
  exists (
    select 1
    from pg_constraint
    where conrelid = 'public.subscription_periods'::regclass
      and conname = 'subscription_periods_subscription_month_key'
  ),
  'subscription periods are unique per subscription and month'
);

select ok(
  exists (
    select 1
    from pg_index
    where indrelid = 'public.movements'::regclass
      and indexrelid::regclass::text = 'public.movements_subscription_period_unique_idx'
      and indisunique
      and indpred is not null
  ),
  'generated movements are unique per period'
);

select ok(
  (select relrowsecurity from pg_class where oid = 'public.subscriptions'::regclass),
  'subscriptions has RLS enabled'
);

select ok(
  (select relrowsecurity from pg_class where oid = 'public.subscription_periods'::regclass),
  'subscription periods has RLS enabled'
);

select ok(
  exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'subscriptions'
      and policyname = 'subscriptions_select_own'
  ),
  'subscriptions has an owner-isolated select policy'
);

select ok(
  exists (
    select 1
    from pg_policies
    where schemaname = 'public'
      and tablename = 'subscription_periods'
      and policyname = 'subscription_periods_select_own'
  ),
  'subscription periods has an owner-isolated select policy'
);

select ok(
  to_regprocedure('private.process_due_subscriptions()') is not null,
  'the private due subscription processor exists'
);

select ok(
  to_regprocedure('public.retry_subscription_period(bigint)') is not null
    and to_regprocedure('public.skip_subscription_period(bigint)') is not null,
  'retry and skip operations exist'
);

select ok(
  to_regprocedure('public.get_upcoming_subscriptions(integer)') is not null,
  'upcoming subscriptions operation exists'
);

select is(
  private.subscription_due_on('2026-02-01'::date, 31),
  '2026-02-28'::date,
  'day 31 resolves to the last day of February'
);

select is(
  private.subscription_due_on('2026-04-01'::date, 31),
  '2026-04-30'::date,
  'day 31 resolves to the last day of April'
);

select is(
  private.subscription_due_on('2026-05-01'::date, 31),
  '2026-05-31'::date,
  'day 31 remains day 31 in May'
);

select ok(
  position('transfer.user_id = movement_user_id' in pg_get_functiondef(
    'private.validate_movement()'::regprocedure
  )) > 0,
  'movement validation uses the movement owner for transfers'
);

select ok(
  position('subscription_periods' in pg_get_functiondef(
    'public.reset_app_data()'::regprocedure
  )) > 0
    and position('subscriptions' in pg_get_functiondef(
      'public.reset_app_data()'::regprocedure
    )) > 0,
  'reset_app_data includes subscription data'
);

select ok(
  exists (
    select 1
    from pg_trigger
    where tgrelid = 'public.movements'::regclass
      and tgname = 'movements_protect_subscription_period_before_write'
      and not tgisinternal
  ),
  'movement provenance is protected by a trigger'
);

select ok(
  exists (
    select 1
    from pg_trigger
    where tgrelid = 'public.subscriptions'::regclass
      and tgname = 'subscriptions_protect_usage_before_delete'
      and not tgisinternal
  ),
  'subscriptions with periods cannot be deleted'
);

select ok(
  exists (
    select 1
    from pg_attribute
    where attrelid = 'public.account_balances'::regclass
      and attname = 'active_subscription_count'
      and not attisdropped
  )
  and exists (
    select 1
    from pg_attribute
    where attrelid = 'public.category_usage'::regclass
      and attname = 'active_subscription_count'
      and not attisdropped
  )
  and exists (
    select 1
    from pg_attribute
    where attrelid = 'public.payment_channel_usage'::regclass
      and attname = 'active_subscription_count'
      and not attisdropped
  ),
  'usage views expose active subscription counts'
);

select ok(
  exists (
    select 1
    from cron.job
    where jobname = 'cashpt-process-due-subscriptions'
  ),
  'daily subscription processing job is scheduled'
);

select * from finish();

rollback;
