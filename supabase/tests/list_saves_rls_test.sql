-- Local RLS check for supabase/migrations/20261130120000_list_saves.sql.
-- Run against a throwaway Postgres 17 (NOT production):
--   psql -f list_saves_stub_schema.sql && psql -f ../migrations/20261130120000_list_saves.sql && psql -At -f list_saves_rls_test.sql
-- Expected results are in list_saves_rls_expected.txt.
\set ON_ERROR_STOP 0
\set QUIET 1
create or replace function pg_temp.try(label text, q text) returns text language plpgsql as $$
begin execute q; return label || ': OK'; exception when others then return label || ': BLOCKED (' || sqlstate || ' ' || sqlerrm || ')'; end $$;
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111', false);
select app_uid() as me;
select pg_temp.try('1 alice saves bob public list (default user_id)', $q$insert into list_saves(list_id) values ('389894C6-3EE7-49D1-8D10-86DCAE238B7D')$q$);
select pg_temp.try('2 alice saves it again (dup)', $q$insert into list_saves(list_id) values ('389894C6-3EE7-49D1-8D10-86DCAE238B7D')$q$);
select pg_temp.try('3 alice saves bob PRIVATE list', $q$insert into list_saves(list_id) values ('bob-private')$q$);
select pg_temp.try('4 alice saves her OWN list', $q$insert into list_saves(list_id) values ('alice-public')$q$);
select pg_temp.try('5 alice inserts row as bob', $q$insert into list_saves(user_id,list_id) values ('BOB-ID','389894C6-3EE7-49D1-8D10-86DCAE238B7D')$q$);
select pg_temp.try('6 alice saves nonexistent list', $q$insert into list_saves(list_id) values ('nope')$q$);
select pg_temp.try('7 alice updates her row', $q$update list_saves set user_id='BOB-ID'$q$);
select 'alice sees rows: ' || count(*) from list_saves;
reset role;
-- bob's own save made by service (simulating bob) to check isolation
insert into place_lists values ('alice-public2','ALICE-ID','Alice 2',true);
insert into list_saves(user_id,list_id) values ('BOB-ID','alice-public2');
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111', false);
select 'alice sees rows after bob saved: ' || count(*) from list_saves;
select pg_temp.try('8 alice deletes bob''s save', $q$delete from list_saves where user_id='BOB-ID'$q$);
reset role;
select '  bob save still exists: ' || count(*) from list_saves where user_id='BOB-ID';
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111', false);
select pg_temp.try('9 alice unsaves her save', $q$delete from list_saves where list_id='389894C6-3EE7-49D1-8D10-86DCAE238B7D'$q$);
select 'alice rows after unsave: ' || count(*) from list_saves;
reset role;
set role anon;
select set_config('request.jwt.claim.sub','', false);
select pg_temp.try('10 anon reads list_saves', $q$select * from list_saves$q$);
select pg_temp.try('11 anon inserts', $q$insert into list_saves(user_id,list_id) values ('BOB-ID','alice-public')$q$);
reset role;
-- cascade: delete list, saves vanish
insert into list_saves(user_id,list_id) values ('ALICE-ID','389894C6-3EE7-49D1-8D10-86DCAE238B7D');
delete from place_lists where id='389894C6-3EE7-49D1-8D10-86DCAE238B7D';
select '12 saves after list deleted: ' || count(*) from list_saves where list_id='389894C6-3EE7-49D1-8D10-86DCAE238B7D';
-- purchased path: create list_purchases and a private purchased list
create table public.list_purchases (user_id text, list_id uuid);
insert into place_lists values ('aaaaaaaa-0000-0000-0000-000000000001','BOB-ID','Paid public',true);
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111', false);
select '13 purchased fn (not bought): ' || mesa_has_purchased_list('aaaaaaaa-0000-0000-0000-000000000001');
reset role;
insert into list_purchases values ('ALICE-ID','aaaaaaaa-0000-0000-0000-000000000001');
set role authenticated;
select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111', false);
select '14 purchased fn (bought): ' || mesa_has_purchased_list('aaaaaaaa-0000-0000-0000-000000000001');
select pg_temp.try('15 alice saves bought public list', $q$insert into list_saves(list_id) values ('aaaaaaaa-0000-0000-0000-000000000001')$q$);
reset role;
set role anon;
select pg_temp.try('16 anon calls purchased fn', $q$select mesa_has_purchased_list('x')$q$);
reset role;
