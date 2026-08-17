do $$
declare
  movement_count bigint;
begin
  select count(*)
    into movement_count
  from public.movements;

  if movement_count > 0 then
    raise exception using
      errcode = '23514',
      message = 'CATEGORY_MIGRATION_REQUIRES_EMPTY_MOVEMENTS';
  end if;
end;
$$;

alter table public.categories
  add constraint categories_id_user_type_key unique (id, user_id, type);

alter table public.movements
  add column category_id bigint not null;

alter table public.movements
  add constraint movements_category_user_type_fkey
  foreign key (category_id, user_id, type)
  references public.categories (id, user_id, type)
  on delete restrict;

create index movements_category_user_idx
  on public.movements (category_id, user_id);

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

  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

create trigger categories_protect_type_before_update
before update of type on public.categories
for each row execute function private.protect_category_usage();

create trigger categories_protect_usage_before_delete
before delete on public.categories
for each row execute function private.protect_category_usage();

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
  count(movement.id)::bigint as movement_count
from public.categories as category
left join public.movements as movement
  on movement.category_id = category.id
  and movement.user_id = category.user_id
group by
  category.id,
  category.user_id,
  category.name,
  category.type,
  category.is_archived,
  category.created_at;

revoke all on table public.category_usage from public, anon;
grant select on table public.category_usage to authenticated;

revoke all on function private.protect_category_usage() from public, anon, authenticated;
