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
  target_period_month date;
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

  target_period_month := date_trunc('month', subscription_row.next_charge_on)::date;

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
    target_period_month,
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
