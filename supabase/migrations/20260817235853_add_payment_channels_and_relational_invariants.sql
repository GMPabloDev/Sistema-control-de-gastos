create table public.payment_channels (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  account_id bigint not null,
  name text not null,
  type text not null,
  is_archived boolean not null default false,
  created_at timestamptz not null default now(),
  constraint payment_channels_name_check check (
    name = btrim(name) and char_length(name) > 0
  ),
  constraint payment_channels_type_check check (
    type in ('debit_card', 'yape', 'plin', 'other')
  ),
  constraint payment_channels_account_user_fkey
    foreign key (account_id, user_id)
    references public.accounts (id, user_id)
    on delete restrict,
  constraint payment_channels_id_user_account_key unique (id, user_id, account_id)
);

create index payment_channels_user_archived_idx
  on public.payment_channels (user_id, is_archived);

create index payment_channels_account_user_idx
  on public.payment_channels (account_id, user_id);

create unique index payment_channels_user_account_name_unique_idx
  on public.payment_channels (user_id, account_id, lower(name));

alter table public.payment_channels enable row level security;

create policy "payment_channels_select_own"
  on public.payment_channels
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "payment_channels_insert_own"
  on public.payment_channels
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "payment_channels_update_own"
  on public.payment_channels
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "payment_channels_delete_own"
  on public.payment_channels
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

create or replace function private.validate_payment_channel()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  account_type text;
  account_is_archived boolean;
begin
  if tg_op = 'INSERT'
    or old.account_id is distinct from new.account_id
    or old.user_id is distinct from new.user_id then
    select account_row.type, account_row.is_archived
      into account_type, account_is_archived
    from public.accounts as account_row
    where account_row.id = new.account_id
      and account_row.user_id = new.user_id;

    if not found then
      raise exception using
        errcode = '23503',
        message = 'PAYMENT_CHANNEL_ACCOUNT_NOT_FOUND';
    end if;

    if account_type <> 'bank' then
      raise exception using
        errcode = '23514',
        message = 'PAYMENT_CHANNEL_ACCOUNT_NOT_BANK';
    end if;

    if account_is_archived then
      raise exception using
        errcode = '23514',
        message = 'PAYMENT_CHANNEL_ACCOUNT_ARCHIVED';
    end if;
  end if;

  return new;
end;
$$;

create trigger payment_channels_validate_before_write
before insert or update of account_id, user_id on public.payment_channels
for each row execute function private.validate_payment_channel();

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

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

alter table public.movements
  add column payment_channel_id bigint null;

alter table public.movements
  add constraint movements_payment_channel_user_account_fkey
  foreign key (payment_channel_id, user_id, account_id)
  references public.payment_channels (id, user_id, account_id)
  on delete restrict;

create index movements_payment_channel_user_idx
  on public.movements (payment_channel_id, user_id);

create trigger payment_channels_protect_usage_before_update
before update of account_id on public.payment_channels
for each row execute function private.protect_payment_channel_usage();

create trigger payment_channels_protect_usage_before_delete
before delete on public.payment_channels
for each row execute function private.protect_payment_channel_usage();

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
begin
  if tg_op <> 'DELETE' and new.occurred_on > current_date then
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
        where transfer.user_id = (select auth.uid())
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
    and old.type = 'bank'
    and new.type = 'cash'
    and exists (
      select 1
      from public.payment_channels as channel
      where channel.account_id = old.id
        and channel.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'ACCOUNT_HAS_PAYMENT_CHANNELS';
  end if;

  if tg_op = 'UPDATE'
    and (old.currency is distinct from new.currency or old.opening_balance is distinct from new.opening_balance)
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
    ) then
    raise exception using
      errcode = '23514',
      message = 'ACCOUNT_HAS_MOVEMENTS';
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
    ) then
    raise exception using
      errcode = '23503',
      message = 'ACCOUNT_HAS_MOVEMENTS';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

drop trigger accounts_protect_financial_base_before_update on public.accounts;

create trigger accounts_protect_financial_base_before_update
before update of currency, opening_balance, type on public.accounts
for each row execute function private.protect_account_financial_base();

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
  ) as payment_channel_count
from public.accounts as account;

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
  count(movement.id)::bigint as movement_count
from public.payment_channels as channel
left join public.movements as movement
  on movement.payment_channel_id = channel.id
  and movement.user_id = channel.user_id
group by
  channel.id,
  channel.user_id,
  channel.account_id,
  channel.name,
  channel.type,
  channel.is_archived,
  channel.created_at;

revoke all on table public.payment_channels from public, anon;
revoke all on sequence public.payment_channels_id_seq from public, anon;
revoke all on table public.payment_channel_usage from public, anon;
revoke all on table public.account_balances from public, anon;

grant select, insert, update, delete on table public.payment_channels to authenticated;
grant usage, select on sequence public.payment_channels_id_seq to authenticated;
grant select on table public.payment_channel_usage to authenticated;
grant select on table public.account_balances to authenticated;

revoke all on function private.validate_payment_channel() from public, anon, authenticated;
revoke all on function private.protect_payment_channel_usage() from public, anon, authenticated;
revoke all on function private.validate_movement() from public, anon, authenticated;
revoke all on function private.protect_account_financial_base() from public, anon, authenticated;
