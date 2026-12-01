do $$ begin
  if not exists(select from pg_roles where rolname='vaakku_app') then create role vaakku_app login; end if;
  if not exists(select from pg_roles where rolname='vaakku_ro') then create role vaakku_ro login; end if;
end $$;
grant usage on schema public to vaakku_app, vaakku_ro;
grant select,insert,update on all tables in schema public to vaakku_app;
revoke update on journal_entries,journal_lines,stock_movements,audit_log,deal_confirmations from vaakku_app;
grant select on all tables in schema public to vaakku_ro;
alter role vaakku_ro set default_transaction_read_only=on;
