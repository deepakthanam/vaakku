-- Demo seed. Fixed ids so the simulator and demo can refer to them. Safe on an empty schema only; reset.py drops first.
insert into users(id,phone,display_name,language) values
 ('00000000-0000-4000-8000-000000000001','+919999900001','Suresh','ml'),
 ('00000000-0000-4000-8000-000000000002','+919999900002','Anu','ml'),
 ('00000000-0000-4000-8000-000000000003','+919999900003','Ravi','hi'),
 ('00000000-0000-4000-8000-000000000004','+919999900004','Babu','hi');
insert into businesses(id,name,owner_user_id,default_language,claimed) values
 ('00000000-0000-4000-8000-0000000000a1','Kochi Vegetable Traders','00000000-0000-4000-8000-000000000001','ml',true),
 ('00000000-0000-4000-8000-0000000000b1','Ravi Traders','00000000-0000-4000-8000-000000000003','hi',true),
 ('00000000-0000-4000-8000-0000000000b2','Babu Stores','00000000-0000-4000-8000-000000000004','hi',true);
insert into memberships values
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-000000000001','owner'),
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-000000000002','staff'),
 ('00000000-0000-4000-8000-0000000000b1','00000000-0000-4000-8000-000000000003','owner'),
 ('00000000-0000-4000-8000-0000000000b2','00000000-0000-4000-8000-000000000004','owner');
insert into parties(id,business_id,counterparty_business_id,display_name,phone,language,claimed) values
 ('00000000-0000-4000-8000-0000000000c1','00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000b1','Ravi Traders','+919999900003','hi',true),
 ('00000000-0000-4000-8000-0000000000c2','00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000b2','Babu Stores','+919999900004','hi',true),
 ('00000000-0000-4000-8000-0000000000c3','00000000-0000-4000-8000-0000000000b1','00000000-0000-4000-8000-0000000000a1','Kochi Vegetable Traders','+919999900001','ml',true),
 ('00000000-0000-4000-8000-0000000000c4','00000000-0000-4000-8000-0000000000b2','00000000-0000-4000-8000-0000000000a1','Kochi Vegetable Traders','+919999900001','ml',true);
insert into items(id,business_id,name,aliases,unit) values
 ('00000000-0000-4000-8000-0000000000d1','00000000-0000-4000-8000-0000000000a1','Onion','{onions,ulli,savala,sabola,pyaaz,pyaz,kanda,vengayam,സവാള,ഉള്ളി,प्याज,प्याज़,வெங்காயம்}','kg'),
 ('00000000-0000-4000-8000-0000000000d2','00000000-0000-4000-8000-0000000000a1','Potato','{potatoes,kizhangu,urulakkizhangu,aloo,alu,urulaikizhangu,ഉരുളക്കിഴങ്ങ്,ഉരുളക്കിഴങ്,आलू,உருளைக்கிழங்கு}','kg'),
 ('00000000-0000-4000-8000-0000000000d3','00000000-0000-4000-8000-0000000000a1','Tomato','{tomatoes,thakkali,tamatar,takkali,തക്കാളി,टमाटर,தக்காளி}','kg');
insert into stock_levels values
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000d1',500),
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000d2',300),
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000d3',120);
insert into credit_policies values
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000c1',2500000,30),
 ('00000000-0000-4000-8000-0000000000a1','00000000-0000-4000-8000-0000000000c2',1000000,30);
insert into accounts(business_id,code,name,type)
 select b.id,a.* from businesses b cross join (values('1100','Accounts Receivable','asset'),('1200','Inventory','asset'),
 ('2100','Accounts Payable','liability'),('4000','Sales','income'),('5000','Purchases','expense')) a(code,name,type);
-- Opening balances as balanced opening entries (no equity account in the demo chart, so against Sales).
with e as (insert into journal_entries(business_id,kind,memo) values
 ('00000000-0000-4000-8000-0000000000a1','opening','opening balance Ravi Traders') returning id)
insert into journal_lines(entry_id,account_id,party_id,debit_paise,credit_paise)
 select e.id,a.id,case when a.code='1100' then '00000000-0000-4000-8000-0000000000c1'::uuid end,
 case when a.code='1100' then 400000 else 0 end,case when a.code='4000' then 400000 else 0 end
 from e,accounts a where a.business_id='00000000-0000-4000-8000-0000000000a1' and a.code in('1100','4000');
with e as (insert into journal_entries(business_id,kind,memo) values
 ('00000000-0000-4000-8000-0000000000a1','opening','opening balance Babu Stores') returning id)
insert into journal_lines(entry_id,account_id,party_id,debit_paise,credit_paise)
 select e.id,a.id,case when a.code='1100' then '00000000-0000-4000-8000-0000000000c2'::uuid end,
 case when a.code='1100' then 820000 else 0 end,case when a.code='4000' then 820000 else 0 end
 from e,accounts a where a.business_id='00000000-0000-4000-8000-0000000000a1' and a.code in('1100','4000');
