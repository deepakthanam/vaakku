create extension if not exists pgcrypto;

create table businesses(
  id uuid primary key default gen_random_uuid(), name text not null, owner_user_id uuid,
  default_language text not null default 'en', claimed boolean not null default true,
  created_at timestamptz not null default now());

create table users(
  id uuid primary key default gen_random_uuid(), firebase_uid text unique, phone text unique,
  display_name text not null default '', language text not null default 'en',
  fcm_tokens text[] not null default '{}', created_at timestamptz not null default now());
alter table businesses add foreign key(owner_user_id) references users(id);

create table memberships(
  business_id uuid references businesses, user_id uuid references users,
  role text not null check(role in('owner','staff')), primary key(business_id,user_id));

create table parties(
  id uuid primary key default gen_random_uuid(), business_id uuid not null references businesses,
  counterparty_business_id uuid references businesses, display_name text not null, phone text,
  language text not null default 'en', claimed boolean not null default false,
  unique(business_id,counterparty_business_id));

create table items(
  id uuid primary key default gen_random_uuid(), business_id uuid not null references businesses,
  name text not null, aliases text[] not null default '{}', unit text not null default 'kg',
  unique(business_id,name));

create table stock_levels(
  business_id uuid references businesses, item_id uuid references items,
  quantity numeric(14,3) not null default 0, primary key(business_id,item_id));

create table credit_policies(
  business_id uuid references businesses, party_id uuid references parties,
  limit_paise bigint not null check(limit_paise>=0), max_days int not null default 30,
  primary key(business_id,party_id));

create table sessions(
  id uuid primary key default gen_random_uuid(), mode text not null check(mode in('counter','call','reach')),
  seller_business_id uuid not null references businesses, buyer_business_id uuid references businesses,
  buyer_party_id uuid references parties, created_by uuid references users,
  join_code text unique, guest_token_hash text,
  seller_language text not null default 'ml', buyer_language text not null default 'hi',
  created_at timestamptz not null default now(), closed_at timestamptz,
  voice_cost_micro_usd bigint not null default 0, typed_input boolean not null default false);

create table deals(
  id uuid primary key default gen_random_uuid(), session_id uuid not null references sessions,
  seller_business_id uuid not null references businesses, buyer_business_id uuid not null references businesses,
  item_id uuid not null references items, quantity numeric(14,3) not null check(quantity>0), unit text not null,
  base_quantity numeric(14,3) not null check(base_quantity>0), rate_paise bigint not null check(rate_paise>0),
  total_paise bigint not null check(total_paise>0), due_date date not null, version int not null,
  state text not null, mode text not null, low_confidence text[] not null default '{}',
  created_at timestamptz not null default now(), committed_at timestamptz, reversed_at timestamptz,
  voice_cost_micro_usd bigint);
create index on deals(session_id);
create index on deals(seller_business_id, committed_at);

create table deal_confirmations(
  id uuid primary key default gen_random_uuid(), deal_id uuid not null references deals, deal_version int not null,
  party text not null check(party in('seller','buyer')), answer text not null check(answer in('yes','no')),
  method text not null check(method in('voice_channel','voice_directed','tap')),
  clip_gcs_uri text not null check(clip_gcs_uri<>''), language text, created_at timestamptz not null default now(),
  unique(deal_id,deal_version,party));

create table approvals(
  id uuid primary key default gen_random_uuid(), deal_id uuid not null references deals, deal_version int not null,
  reason text not null, summary text, requested_at timestamptz not null default now(), decided_at timestamptz,
  decision text check(decision in('approved','rejected','timeout')),
  decided_by_user_id uuid references users, note text,
  unique(deal_id,deal_version),
  check(decision is null or decision='timeout' or decided_by_user_id is not null));

create table stock_movements(
  id uuid primary key default gen_random_uuid(), business_id uuid not null references businesses,
  item_id uuid not null references items, delta numeric(14,3) not null, deal_id uuid references deals,
  reverses_movement_id uuid unique references stock_movements, created_at timestamptz not null default now());

create table accounts(
  id uuid primary key default gen_random_uuid(), business_id uuid not null references businesses,
  code text not null, name text not null,
  type text not null check(type in('asset','liability','equity','income','expense')), unique(business_id,code));

create table journal_entries(
  id uuid primary key default gen_random_uuid(), business_id uuid not null references businesses,
  deal_id uuid references deals, kind text not null check(kind in('sale','purchase','reversal','opening')),
  reverses_entry_id uuid unique references journal_entries, memo text,
  created_at timestamptz not null default now());
create unique index one_entry_per_deal on journal_entries(business_id,deal_id,kind) where kind in('sale','purchase');

create table journal_lines(
  id uuid primary key default gen_random_uuid(), entry_id uuid not null references journal_entries,
  account_id uuid not null references accounts, party_id uuid references parties,
  debit_paise bigint not null default 0 check(debit_paise>=0),
  credit_paise bigint not null default 0 check(credit_paise>=0),
  check((debit_paise=0)<>(credit_paise=0)));
create index on journal_lines(party_id);
create index on journal_lines(entry_id);

create table reminders(
  id uuid primary key default gen_random_uuid(), deal_id uuid not null unique references deals,
  due_date date not null, task_name text,
  status text not null default 'pending' check(status in('pending','scheduled','sent','cancelled','paid')));

create table tool_calls(
  id uuid primary key default gen_random_uuid(), session_id uuid not null references sessions, deal_id uuid,
  deal_version int, tool text not null, args jsonb not null, result jsonb, latency_ms int,
  created_at timestamptz not null default now());

create table audit_log(
  id uuid primary key default gen_random_uuid(), actor text not null, action text not null,
  subject text not null, detail jsonb not null default '{}', created_at timestamptz not null default now());

-- A journal entry must balance and have lines by the time the transaction commits.
create function assert_balanced() returns trigger language plpgsql as $$
declare e uuid; d bigint; c bigint;
begin
  if tg_table_name='journal_entries' then e:=new.id; else e:=new.entry_id; end if;
  select coalesce(sum(debit_paise),0),coalesce(sum(credit_paise),0) into d,c from journal_lines where entry_id=e;
  if d<>c or d=0 then
    raise exception 'entry % does not balance: debit % credit %',e,d,c using errcode='check_violation';
  end if;
  return null;
end $$;
create constraint trigger balanced_line after insert on journal_lines
  deferrable initially deferred for each row execute function assert_balanced();
create constraint trigger balanced_entry after insert on journal_entries
  deferrable initially deferred for each row execute function assert_balanced();

-- The invariant, in the database: no ledger entry without two yeses to the deal's current version.
create function assert_both_yes() returns trigger language plpgsql as $$
begin
  if new.kind in('sale','purchase') then
    if new.deal_id is null then
      raise exception 'sale and purchase entries need a deal' using errcode='check_violation';
    end if;
    if (select count(*) from deal_confirmations c join deals d on d.id=c.deal_id
        where d.id=new.deal_id and c.deal_version=d.version and c.answer='yes')<>2 then
      raise exception 'deal % lacks two confirmations of its current version',new.deal_id using errcode='check_violation';
    end if;
  end if;
  return new;
end $$;
create trigger both_yes before insert on journal_entries for each row execute function assert_both_yes();

-- Terms cannot change without a new version, nor after commit.
create function guard_deal_update() returns trigger language plpgsql as $$
begin
  if (old.item_id,old.quantity,old.unit,old.rate_paise,old.total_paise,old.due_date) is distinct from
     (new.item_id,new.quantity,new.unit,new.rate_paise,new.total_paise,new.due_date) then
    if new.version<=old.version then
      raise exception 'terms changed without a new version' using errcode='check_violation'; end if;
    if old.state in('COMMITTED','REVERSED') then
      raise exception 'recorded deals are immutable' using errcode='check_violation'; end if;
  end if;
  if (old.state='COMMITTED' and new.state not in('COMMITTED','REVERSED'))
     or (old.state='REVERSED' and new.state<>'REVERSED') then
    raise exception 'cannot leave %',old.state using errcode='check_violation'; end if;
  return new;
end $$;
create trigger guard_deal before update on deals for each row execute function guard_deal_update();

-- Append-only applies to everyone, including the table owner.
create function no_mutation() returns trigger language plpgsql as $$
begin raise exception '% is append-only',tg_table_name using errcode='insufficient_privilege'; end $$;
create trigger ro before update or delete on journal_entries for each row execute function no_mutation();
create trigger ro before update or delete on journal_lines for each row execute function no_mutation();
create trigger ro before update or delete on stock_movements for each row execute function no_mutation();
create trigger ro before update or delete on audit_log for each row execute function no_mutation();
create trigger ro before update or delete on deal_confirmations for each row execute function no_mutation();
