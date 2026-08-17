create table public.transfers (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  source_account_id bigint not null,
  destination_account_id bigint not null,
  amount numeric(14, 2) not null,
  occurred_on date not null default current_date,
  description text,
  created_at timestamptz not null default now(),
  constraint transfers_amount_check check (amount > 0),
  constraint transfers_accounts_different_check check (source_account_id <> destination_account_id),
  constraint transfers_description_check check (
    description is null or (description = btrim(description) and char_length(description) > 0)
  ),
  constraint transfers_source_account_user_fkey
    foreign key (source_account_id, user_id)
    references public.accounts (id, user_id)
    on delete restrict,
  constraint transfers_destination_account_user_fkey
    foreign key (destination_account_id, user_id)
    references public.accounts (id, user_id)
    on delete restrict
);

create index transfers_user_occurred_idx
  on public.transfers (user_id, occurred_on desc, id desc);

create index transfers_source_account_user_idx
  on public.transfers (source_account_id, user_id);

create index transfers_destination_account_user_idx
  on public.transfers (destination_account_id, user_id);

alter table public.transfers enable row level security;

create policy "transfers_select_own"
  on public.transfers
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "transfers_insert_own"
  on public.transfers
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "transfers_update_own"
  on public.transfers
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "transfers_delete_own"
  on public.transfers
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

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
  account_count integer;
begin
  if tg_op <> 'DELETE' and new.occurred_on > current_date then
    raise exception using
      errcode = '22023',
      message = 'MOVEMENT_DATE_IN_FUTURE';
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

create or replace function private.validate_transfer()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  affected_account_ids bigint[];
  target_account_id bigint;
  opening_balance numeric;
  account_balance numeric;
  source_currency text;
  destination_currency text;
  account_is_archived boolean;
  account_count integer;
begin
  if tg_op <> 'DELETE' and new.occurred_on > current_date then
    raise exception using
      errcode = '22023',
      message = 'TRANSFER_DATE_IN_FUTURE';
  end if;

  if tg_op = 'INSERT' then
    affected_account_ids := array[new.source_account_id, new.destination_account_id];
  elsif tg_op = 'UPDATE' then
    affected_account_ids := array[
      old.source_account_id,
      old.destination_account_id,
      new.source_account_id,
      new.destination_account_id
    ];
  else
    affected_account_ids := array[old.source_account_id, old.destination_account_id];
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
      message = 'TRANSFER_ACCOUNT_NOT_FOUND';
  end if;

  perform account_row.id
  from public.accounts as account_row
  where account_row.id = any(affected_account_ids)
  order by account_row.id
  for update;

  select source_account.currency, destination_account.currency
    into source_currency, destination_currency
  from public.accounts as source_account
  join public.accounts as destination_account
    on destination_account.id = case
      when tg_op = 'DELETE' then old.destination_account_id
      else new.destination_account_id
    end
  where source_account.id = case
    when tg_op = 'DELETE' then old.source_account_id
    else new.source_account_id
  end;

  if source_currency is distinct from destination_currency then
    raise exception using
      errcode = '23514',
      message = 'TRANSFER_CURRENCY_MISMATCH';
  end if;

  if tg_op in ('INSERT', 'UPDATE') then
    if tg_op = 'INSERT' or old.source_account_id is distinct from new.source_account_id then
      select account_row.is_archived
        into account_is_archived
      from public.accounts as account_row
      where account_row.id = new.source_account_id;

      if account_is_archived then
        raise exception using
          errcode = '23514',
          message = 'TRANSFER_SOURCE_ACCOUNT_ARCHIVED';
      end if;
    end if;

    if tg_op = 'INSERT' or old.destination_account_id is distinct from new.destination_account_id then
      select account_row.is_archived
        into account_is_archived
      from public.accounts as account_row
      where account_row.id = new.destination_account_id;

      if account_is_archived then
        raise exception using
          errcode = '23514',
          message = 'TRANSFER_DESTINATION_ACCOUNT_ARCHIVED';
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

    select account_balance + coalesce(
      sum(
        case
          when transfer.source_account_id = target_account_id then -transfer.amount
          else transfer.amount
        end
      ),
      0::numeric
    )
      into account_balance
    from public.transfers as transfer
    where transfer.user_id = (select auth.uid())
      and (
        transfer.source_account_id = target_account_id
        or transfer.destination_account_id = target_account_id
      );

    if tg_op = 'INSERT' then
      if target_account_id = new.source_account_id then
        account_balance := account_balance - new.amount;
      elsif target_account_id = new.destination_account_id then
        account_balance := account_balance + new.amount;
      end if;
    elsif tg_op = 'UPDATE' then
      if target_account_id = old.source_account_id then
        account_balance := account_balance + old.amount;
      elsif target_account_id = old.destination_account_id then
        account_balance := account_balance - old.amount;
      end if;
      if target_account_id = new.source_account_id then
        account_balance := account_balance - new.amount;
      elsif target_account_id = new.destination_account_id then
        account_balance := account_balance + new.amount;
      end if;
    elsif target_account_id = old.source_account_id then
      account_balance := account_balance + old.amount;
    elsif target_account_id = old.destination_account_id then
      account_balance := account_balance - old.amount;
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

create trigger transfers_validate_before_write
before insert or update or delete on public.transfers
for each row execute function private.validate_transfer();

create or replace function private.protect_account_financial_base()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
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
  ) as transfer_count
from public.accounts as account;

revoke all on table public.transfers from public, anon;
revoke all on sequence public.transfers_id_seq from public, anon;
revoke all on table public.account_balances from public, anon;

grant select, insert, update, delete on table public.transfers to authenticated;
grant usage, select on sequence public.transfers_id_seq to authenticated;
grant select on table public.account_balances to authenticated;

revoke all on function private.validate_transfer() from public, anon, authenticated;
