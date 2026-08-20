grant execute on function private.current_lima_date() to authenticated, service_role;
grant execute on function private.subscription_due_on(date, smallint) to authenticated, service_role;
