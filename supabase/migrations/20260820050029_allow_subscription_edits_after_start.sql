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

  if tg_op = 'INSERT'
    or new.first_charge_on is distinct from old.first_charge_on then
    if new.first_charge_on < lima_today then
      raise exception using
        errcode = '22023',
        message = 'SUBSCRIPTION_FIRST_DATE_IN_PAST';
    end if;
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
      if new.cancelled_at is null
        or old.cancelled_at is distinct from new.cancelled_at then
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

revoke all on function private.validate_subscription() from public, anon, authenticated;
