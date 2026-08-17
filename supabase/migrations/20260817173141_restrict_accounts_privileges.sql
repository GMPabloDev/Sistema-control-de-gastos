revoke all on table public.accounts from authenticated;
revoke all on sequence public.accounts_id_seq from authenticated;

grant select, insert, update, delete on table public.accounts to authenticated;
grant usage, select on sequence public.accounts_id_seq to authenticated;
