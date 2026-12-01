-- Pub/Sub and Cloud Tasks deliver at least once; a person must be told at most once per deal and kind (and day, for sweeps).
create table notifications(
  deal_id uuid not null references deals, kind text not null check(kind in('receipt','reversed','reminder','overdue')),
  business_id uuid not null references businesses, on_date date not null default '2000-01-01',
  delivered int not null default 0, created_at timestamptz not null default now(),
  primary key(deal_id,kind,business_id,on_date));
grant select,insert,update on notifications to vaakku_app;
grant select on notifications to vaakku_ro;
