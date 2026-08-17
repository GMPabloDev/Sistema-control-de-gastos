create schema if not exists private;

revoke all on schema private from public, anon, authenticated;

alter table public.accounts
  add constraint accounts_id_user_key unique (id, user_id);

create table public.movements (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  account_id bigint not null,
  type text not null,
  amount numeric(14, 2) not null,
  occurred_on date not null default current_date,
  description text,
  created_at timestamptz not null default now(),
  constraint movements_type_check check (type in ('income', 'expense')),
  constraint movements_amount_check check (amount > 0),
  constraint movements_description_check check (
    description is null or (description = btrim(description) and char_length(description) > 0)
  ),
  constraint movements_account_user_fkey
    foreign key (account_id, user_id)
    references public.accounts (id, user_id)
    on delete restrict
);

create index movements_user_occurred_idx
  on public.movements (user_id, occurred_on desc, id desc);

create index movements_account_user_idx
  on public.movements (account_id, user_id);

alter table public.movements enable row level security;

create policy "movements_select_own"
  on public.movements
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

create policy "movements_insert_own"
  on public.movements
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

create policy "movements_update_own"
  on public.movements
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "movements_delete_own"
  on public.movements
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

create trigger movements_validate_before_write
before insert or update or delete on public.movements
for each row execute function private.validate_movement();

create or replace function private.protect_account_financial_base()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE'
    and (old.currency is distinct from new.currency or old.opening_balance is distinct from new.opening_balance)
    and exists (
      select 1
      from public.movements as movement
      where movement.account_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23514',
      message = 'ACCOUNT_HAS_MOVEMENTS';
  end if;

  if tg_op = 'DELETE'
    and exists (
      select 1
      from public.movements as movement
      where movement.account_id = old.id
        and movement.user_id = old.user_id
    ) then
    raise exception using
      errcode = '23503',
      message = 'ACCOUNT_HAS_MOVEMENTS';
  end if;

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create trigger accounts_protect_financial_base_before_update
before update of currency, opening_balance on public.accounts
for each row execute function private.protect_account_financial_base();

create trigger accounts_protect_financial_base_before_delete
before delete on public.accounts
for each row execute function private.protect_account_financial_base();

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
      sum(case when movement.type = 'income' then movement.amount else -movement.amount end),
      0::numeric
    )
    as current_balance,
  count(movement.id)::bigint as movement_count
from public.accounts as account
left join public.movements as movement
  on movement.account_id = account.id
  and movement.user_id = account.user_id
group by
  account.id,
  account.user_id,
  account.name,
  account.type,
  account.currency,
  account.opening_balance,
  account.is_archived,
  account.created_at;

revoke all on table public.movements from public, anon;
revoke all on sequence public.movements_id_seq from public, anon;
revoke all on table public.account_balances from public, anon;

grant select, insert, update, delete on table public.movements to authenticated;
grant usage, select on sequence public.movements_id_seq to authenticated;
grant select on table public.account_balances to authenticated;

revoke all on function private.validate_movement() from public, anon, authenticated;
revoke all on function private.protect_account_financial_base() from public, anon, authenticated;
