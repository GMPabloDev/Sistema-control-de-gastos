grant usage on schema private to authenticated, service_role;

grant execute on function private.validate_movement() to authenticated, service_role;
grant execute on function private.validate_movement_subscription_period() to authenticated, service_role;
grant execute on function private.protect_account_financial_base() to authenticated, service_role;
grant execute on function private.protect_category_usage() to authenticated, service_role;
grant execute on function private.validate_payment_channel() to authenticated, service_role;
grant execute on function private.protect_payment_channel_usage() to authenticated, service_role;
grant execute on function private.validate_transfer() to authenticated, service_role;
grant execute on function private.validate_category_budget() to authenticated, service_role;
grant execute on function private.validate_subscription() to authenticated, service_role;
grant execute on function private.protect_subscription_usage() to authenticated, service_role;
grant execute on function private.process_subscription_after_write() to authenticated, service_role;
