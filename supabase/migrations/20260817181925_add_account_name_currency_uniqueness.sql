create unique index accounts_user_name_currency_unique_idx
  on public.accounts (user_id, lower(name), currency);
