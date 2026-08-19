create or replace function public.reset_app_data()
returns void
language sql
security definer
set search_path = public
as $$
  truncate table
    public.movements,
    public.transfers,
    public.payment_channels,
    public.categories,
    public.accounts
  restart identity;
$$;

revoke all on function public.reset_app_data() from public, anon, authenticated;
grant execute on function public.reset_app_data() to service_role;