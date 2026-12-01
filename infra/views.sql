-- Run with: sed "s/PROJECT/$GCP_PROJECT_ID/g" infra/views.sql | bq query --use_legacy_sql=false
-- Pub/Sub delivers at least once, so every view works on distinct message ids.
create or replace view `PROJECT.vaakku.v_events` as
select json_value(data,'$.type') type, timestamp(json_value(data,'$.at')) event_at, json_value(data,'$.session_id') session_id,
  json_value(data,'$.deal_id') deal_id, data
from `PROJECT.vaakku.events` qualify row_number() over(partition by message_id order by publish_time)=1;

create or replace view `PROJECT.vaakku.v_latency` as
select date(event_at,'Asia/Kolkata') day, count(*) turns, approx_quantiles(ms,100)[offset(50)] p50_ms, approx_quantiles(ms,100)[offset(95)] p95_ms,
  round(countif(ms<1000)/count(*),3) share_under_1s
from (select event_at, cast(json_value(data,'$.ms') as int64) ms from `PROJECT.vaakku.v_events` where type='turn.latency') group by 1;

create or replace view `PROJECT.vaakku.v_sessions` as
select session_id, event_at closed_at, json_value(data,'$.state') state, json_value(data,'$.languages') languages,
  cast(json_value(data,'$.cost_micro_usd') as int64)/1e6 cost_usd, json_value(data,'$.no_typing')='true' no_typing,
  cast(json_value(data,'$.seconds') as int64) seconds
from `PROJECT.vaakku.v_events` where type='session.closed';

create or replace view `PROJECT.vaakku.v_kpis` as
select date(closed_at,'Asia/Kolkata') day, count(*) sessions, countif(state='COMMITTED') recorded,
  round(safe_divide(countif(state='COMMITTED' and no_typing),countif(state='COMMITTED')),3) share_recorded_without_typing,
  round(safe_divide(sum(if(state='COMMITTED',cost_usd,0)),countif(state='COMMITTED')),4) cost_per_deal_usd,
  string_agg(distinct languages) language_pairs
from `PROJECT.vaakku.v_sessions` group by 1;

create or replace view `PROJECT.vaakku.v_exceptions` as
select date(event_at,'Asia/Kolkata') day, json_value(data,'$.kind') kind, count(*) n from `PROJECT.vaakku.v_events` where type='deal.exception' group by 1,2;
