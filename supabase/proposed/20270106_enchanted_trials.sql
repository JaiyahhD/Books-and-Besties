-- Enchanted Trials, after 20270105_monthly_rollover.sql. Preserve all existing activity IDs and data.
begin;
do $$begin
 if to_regclass('public.society_monthly_activity_openings') is null then raise exception 'Install monthly rollover first';end if;
end$$;
alter table public.campus_bingo_marks add column if not exists book_title text;
alter table public.campus_bingo_marks add column if not exists book_author text;
-- Only the new opt-in boards require book details. Legacy marks stay valid.
create or replace function public.society_bingo_book_check() returns trigger language plpgsql security definer set search_path='' as $$
declare cfg jsonb;
begin
 select template_config into cfg from public.campus_activities where id=new.activity_id;
 if cfg->>'collect_books'='true' and new.square_index::text is distinct from cfg->>'free_index' and
  (coalesce(length(trim(new.book_title)),0) not between 1 and 150 or coalesce(length(trim(new.book_author)),0) not between 1 and 100)
 then raise exception 'Enter a qualifying book title and author';end if;
 return new;
end$$;
drop trigger if exists society_bingo_book_check on public.campus_bingo_marks;
create trigger society_bingo_book_check before insert on public.campus_bingo_marks for each row execute function public.society_bingo_book_check();

-- Quest responses are personal, including goals, quiz answers and reading choices.
create table if not exists public.society_quest_responses(
 activity_id uuid not null references public.campus_activities(id),
 member_id uuid not null references public.profiles(id),
 mission_id uuid not null,
 response jsonb not null,
 submitted_at timestamptz not null default now(),
 primary key(activity_id,member_id,mission_id)
);
alter table public.society_quest_responses enable row level security;
revoke all on public.society_quest_responses from public,anon,authenticated;
grant select on public.society_quest_responses to authenticated;
drop policy if exists personal_quest_response on public.society_quest_responses;
create policy personal_quest_response on public.society_quest_responses for select to authenticated using(member_id=auth.uid() and public.society_approved(auth.uid()));
create or replace function public.society_quest_response_required() returns trigger language plpgsql security definer set search_path='' as $$
declare m jsonb; mode text;
begin
 select case when template_config->>'participation_mode'='community' then 'community' else 'individual' end into mode from public.campus_activities where id=new.activity_id;
 if new.participation_mode is distinct from mode then raise exception 'Quest participation mode does not match the activity';end if;
 select i into m from public.campus_activities a cross join lateral jsonb_array_elements(a.template_config->'missions') i
 where a.id=new.activity_id and i->>'id'=new.mission_id::text;
 if m is null then raise exception 'Unknown quest mission';end if;
 if coalesce(m->>'mission_type','checkoff')<>'checkoff' and not exists(select 1 from public.society_quest_responses r where r.activity_id=new.activity_id and r.member_id=new.member_id and r.mission_id=new.mission_id) then
  raise exception 'Complete the interactive quest before marking it done';end if;
 return new;
end$$;
drop trigger if exists society_quest_response_required on public.campus_side_quest_completions;
create trigger society_quest_response_required before insert on public.campus_side_quest_completions for each row execute function public.society_quest_response_required();

create or replace function public.society_submit_quest(p_activity uuid,p_mission uuid,p_values jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); cfg jsonb; m jsonb; kind text; participation text; outcome text:=''; expected integer; idx integer; a integer:=0;b integer:=0;c integer:=0;v text; saved jsonb;
begin
 if not public.society_approved(u) or not public.society_activity_open(p_activity,'side_quest') or not public.can_play_campus_side_quest(p_activity) then raise exception 'This quest is not open to you';end if;
 perform pg_advisory_xact_lock(hashtextextended(p_activity::text,0));
 select template_config into cfg from public.campus_activities where id=p_activity;
 select i into m from jsonb_array_elements(cfg->'missions') i where i->>'id'=p_mission::text;
 if m is null then raise exception 'Unknown quest';end if;
 kind:=coalesce(m->>'mission_type','checkoff'); participation:=case when cfg->>'participation_mode'='community' then 'community' else 'individual' end;
 if participation='community' and exists(select 1 from public.campus_side_quest_completions where activity_id=p_activity and mission_id=p_mission and member_id<>u) then raise exception 'Another Bestie already claimed this quest';end if;
 if jsonb_typeof(p_values) is distinct from 'array' or length(p_values::text)>12000 then raise exception 'Invalid quest response';end if;
 if kind='checkoff' then expected:=0;
 elsif kind in('goals','books','response') then expected:=jsonb_array_length(coalesce(m->'labels','["Response"]'::jsonb));
 elsif kind='quiz' then expected:=jsonb_array_length(m->'questions');
 elsif kind='puzzle' then expected:=jsonb_array_length(m->'riddles');
 else raise exception 'Unsupported quest format';end if;
 if expected is null or expected>20 or jsonb_array_length(p_values)<>expected then raise exception 'Complete every quest field';end if;
 if expected>0 then
 for idx in 0..expected-1 loop
  v:=trim(p_values->>idx);
  if coalesce(length(v),0) not between 1 and 500 or jsonb_typeof(p_values->idx)<>'string' then raise exception 'Fill in every answer';end if;
  if kind='quiz' then
   if v='A' then a:=a+1;elsif v='B' then b:=b+1;elsif v='C' then c:=c+1;else raise exception 'Choose A, B or C';end if;
  elsif kind='puzzle' and lower(v) is distinct from lower(trim(m->'riddles'->idx->>'answer')) then raise exception 'One or more riddles still need another try';end if;
 end loop;
 end if;
 if kind='quiz' then
  outcome:=case when a>b and a>c then m->'results'->>0 when b>a and b>c then m->'results'->>1 when c>a and c>b then m->'results'->>2 else 'The Balanced Luminary — your reading personality blends multiple literary paths.' end;
 end if;
 saved:=jsonb_build_object('values',p_values,'result',coalesce(outcome,''));
 insert into public.society_quest_responses(activity_id,member_id,mission_id,response) values(p_activity,u,p_mission,saved)
 on conflict(activity_id,member_id,mission_id) do update set response=excluded.response,submitted_at=now();
 if not exists(select 1 from public.campus_side_quest_completions where activity_id=p_activity and mission_id=p_mission and member_id=u) then
  insert into public.campus_side_quest_completions(activity_id,mission_id,member_id,participation_mode) values(p_activity,p_mission,u,participation);
 end if;
 return saved;
end$$;

create or replace function public.society_alphabet_reward() returns trigger language plpgsql security definer set search_path='' as $$
declare r public.society_alphabet_rounds%rowtype; a public.campus_activities%rowtype; n integer; next_id uuid; snap jsonb; u uuid;
begin
 if upper(new.letter)!~'^[A-Z]$' or not public.society_activity_open(new.activity_id,'alphabet_rush') or not public.society_approved(new.member_id) then return new;end if;
 perform pg_advisory_xact_lock(hashtextextended(new.activity_id::text,0));
 if not public.society_activity_open(new.activity_id,'alphabet_rush') then return new;end if;
 insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(new.activity_id,1,new.activity_id) on conflict(activity_id) do nothing;
 select * into r from public.society_alphabet_rounds where activity_id=new.activity_id for update;
 if r.completed_at is not null then return new;end if;
 select count(distinct upper(letter)) into n from public.campus_alphabet_entries where activity_id=new.activity_id and upper(letter)~'^[A-Z]$';
 -- Award just once per member, valid letter, and round; HQ can correct abused awards.
 perform public.society_award_rule(new.member_id,'alphabet',new.activity_id||':'||upper(new.letter));
 if n<>26 then return new;end if;
 select jsonb_agg(jsonb_build_object('letter',upper(e.letter),'book_title',e.book_title,'book_author',e.book_author,'claimed_by',coalesce(p.display_name,'Bestie')) order by upper(e.letter)) into snap from public.campus_alphabet_entries e left join public.profiles p on p.id=e.member_id where e.activity_id=new.activity_id and upper(e.letter)~'^[A-Z]$';
 update public.society_alphabet_rounds set completed_at=now(),board_snapshot=snap where activity_id=new.activity_id;
 for u in select distinct member_id from public.campus_alphabet_entries where activity_id=new.activity_id and upper(letter)~'^[A-Z]$' order by member_id loop
  perform public.society_grant_crest(u,'alphabet-'||r.round_no,case r.round_no when 1 then 'Letter Adept' when 2 then 'Letter Virtuoso' else 'Alphabet Ascendant' end,new.activity_id::text);
 end loop;
 select * into a from public.campus_activities where id=new.activity_id;
 update public.campus_activities set status='archived',is_active=false where id=new.activity_id;
 if r.round_no<3 then
  insert into public.campus_activities(activity_key,title,slug,activity_type,description,format,template_id,template_config,eligibility,status,starts_at,ends_at,publish_at,is_active,created_by,updated_by,instructions)
  values('society-rush-'||r.root_id||'-'||(r.round_no+1),regexp_replace(a.title,' · Round [123]$','')||' · Round '||(r.round_no+1),'society-rush-'||r.root_id||'-'||(r.round_no+1),a.activity_type,a.description,a.format,a.template_id,a.template_config,a.eligibility,'published',a.starts_at,a.ends_at,a.publish_at,true,a.created_by,a.updated_by,a.instructions) returning id into next_id;
  insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(r.root_id,r.round_no+1,next_id);
 end if;
 return new;
end$$;

create or replace function public.society_alphabet_title_check() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if exists(select 1 from public.campus_activities a where a.id=new.activity_id and a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago')) and upper(left(trim(regexp_replace(trim(new.book_title),'^(the|an|a)[[:space:]]+','','i')),1)) is distinct from new.letter then raise exception 'Book title does not match the claimed letter';end if;
 return new;
end$$;
drop trigger if exists society_alphabet_title_check on public.campus_alphabet_entries;
create trigger society_alphabet_title_check before insert on public.campus_alphabet_entries for each row execute function public.society_alphabet_title_check();
revoke all on function public.society_alphabet_title_check() from public,anon,authenticated;

-- Published community recognition reveals names of full Quest Scroll completers only.
-- No personal responses, diary text, or individual task details are returned.
create or replace function public.society_quest_finishers(p_activity uuid) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare n integer; cfg jsonb;
begin
 if not public.society_approved(auth.uid()) or not public.can_view_campus_activity(p_activity) then raise exception 'Activity access denied';end if;
 select a.template_config into cfg from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id where a.id=p_activity and t.template_key='side_quest' and a.eligibility='all_besties';
 if cfg is null or cfg->>'participation_mode'='community' then return '[]'::jsonb;end if;
 n:=jsonb_array_length(cfg->'missions');if n is null or n=0 then return '[]'::jsonb;end if;
 return coalesce((select jsonb_agg(p.display_name order by p.display_name) from public.profiles p where p.membership_status='approved' and (select count(distinct c.mission_id) from public.campus_side_quest_completions c where c.activity_id=p_activity and c.member_id=p.id and exists(select 1 from jsonb_array_elements(cfg->'missions') m where m->>'id'=c.mission_id::text))=n),'[]'::jsonb);
end$$;

-- One native editor for future monthly template activities. Protect all recorded progress.
create or replace function public.society_write_month_activity(p_month date,p_kind text,p_title text,p_description text,p_config jsonb,p_schedule boolean) returns uuid language plpgsql security definer set search_path='' as $$
declare start_at timestamptz:=p_month::timestamp at time zone 'America/Chicago'; end_at timestamptz:=((p_month+interval '1 month')::timestamp at time zone 'America/Chicago')-interval '1 microsecond'; tid uuid; aid uuid; n integer; typ text; new_status text; k text; m jsonb;
begin
 if p_month is null or p_month<'2027-01-01' or p_month<date_trunc('month',now() at time zone 'America/Chicago')::date or extract(day from p_month)<>1 or coalesce(length(trim(p_title)),0) not between 1 and 150 or jsonb_typeof(p_config) is distinct from 'object' then raise exception 'Choose a valid month and activity title/configuration';end if;
 if p_kind='reading_bingo' then
  typ:='Bingo'; if coalesce(p_config->>'board_size','') not in('3','4','5') or coalesce(p_config->>'mode','') not in('personal','community') or jsonb_typeof(p_config->'prompts') is distinct from 'array' or jsonb_array_length(p_config->'prompts')<>power((p_config->>'board_size')::integer,2) or exists(select 1 from jsonb_array_elements_text(p_config->'prompts') x where coalesce(length(trim(x)),0)<1) then raise exception 'Provide every Bingo square prompt';end if;
 elsif p_kind='alphabet_rush' then typ:='Alphabet Rush';
 elsif p_kind='side_quest' then
  typ:='Side Quest';if jsonb_typeof(p_config->'missions') is distinct from 'array' or jsonb_array_length(p_config->'missions') not between 1 and 20 then raise exception 'Add one to twenty quests';end if;
  for m in select * from jsonb_array_elements(p_config->'missions') loop
   if coalesce(m->>'id','')!~'^[0-9a-fA-F-]{36}$' or coalesce(length(trim(m->>'title')),0)=0 or coalesce(m->>'mission_type','checkoff') not in('checkoff','goals','quiz','puzzle','books','response') then raise exception 'Each quest needs a title, ID and supported type';end if;
  end loop;
  if (select count(distinct x->>'id') from jsonb_array_elements(p_config->'missions') x)<>jsonb_array_length(p_config->'missions') then raise exception 'Quest IDs must be unique';end if;
 else raise exception 'Unknown monthly activity type';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-month:'||p_month,0));
 select id into strict tid from public.campus_activity_templates where template_key=p_kind and is_active;
 select count(*) into n from public.campus_activities where template_id=tid and starts_at>=start_at and starts_at<=end_at;
 if n>1 then raise exception 'Multiple boards or completed rounds already exist. Use the existing records; no changes were made';end if;
 select id into aid from public.campus_activities where template_id=tid and starts_at>=start_at and starts_at<=end_at for update;
 new_status:=case when not coalesce(p_schedule,false) then 'draft' when start_at>now() then 'scheduled' else 'published' end;
 if aid is not null then
  if exists(select 1 from public.campus_bingo_marks where activity_id=aid) or exists(select 1 from public.campus_alphabet_entries where activity_id=aid) or exists(select 1 from public.campus_side_quest_completions where activity_id=aid) or exists(select 1 from public.campus_side_quest_diaries where activity_id=aid) or exists(select 1 from public.society_quest_responses where activity_id=aid) then raise exception 'This activity already has progress; configuration is locked to protect Besties';end if;
  if exists(select 1 from public.campus_activities where id=aid and status='archived') then raise exception 'Archived activity is preserved';end if;
  update public.campus_activities set title=trim(p_title),description=coalesce(p_description,''),template_config=p_config,status=new_status,starts_at=start_at,ends_at=end_at,publish_at=start_at,is_active=(new_status='published'),eligibility='all_besties',updated_by=auth.uid(),updated_at=now() where id=aid;
 else
  k:='society-'||p_kind||'-'||to_char(p_month,'YYYY-MM');
  insert into public.campus_activities(activity_key,slug,title,description,activity_type,format,template_id,template_config,eligibility,status,starts_at,ends_at,publish_at,is_active,created_by,updated_by)
  values(k,k,trim(p_title),coalesce(p_description,''),typ,'template',tid,p_config,'all_besties',new_status,start_at,end_at,start_at,new_status='published',auth.uid(),auth.uid()) returning id into aid;
 end if;
 if p_kind='alphabet_rush' then insert into public.society_alphabet_rounds(root_id,round_no,activity_id) values(aid,1,aid) on conflict(activity_id) do nothing;end if;
 return aid;
end$$;
create or replace function public.society_save_month_activity(p_month date,p_kind text,p_title text,p_description text,p_config jsonb,p_schedule boolean) returns uuid language plpgsql security definer set search_path='' as $$
begin
 if not coalesce(public.society_manage('activities'),false) then raise exception 'Activity management permission required';end if;
 return public.society_write_month_activity(p_month,p_kind,p_title,p_description,p_config,p_schedule);
end$$;
revoke all on function public.society_bingo_book_check(),public.society_quest_response_required(),public.society_write_month_activity(date,text,text,text,jsonb,boolean),public.society_submit_quest(uuid,uuid,jsonb),public.society_quest_finishers(uuid),public.society_save_month_activity(date,text,text,text,jsonb,boolean) from public,anon,authenticated;
grant execute on function public.society_submit_quest(uuid,uuid,jsonb),public.society_quest_finishers(uuid),public.society_save_month_activity(date,text,text,text,jsonb,boolean) to authenticated;
-- January seed is intentionally guarded. Existing progress and previously completed boards cannot be overwritten.
do $$
begin
 if (now() at time zone 'America/Chicago')::date>='2027-01-01' then raise notice 'January has already begun. Prepare the approved activities in HQ if needed.';return;end if;
 begin perform public.society_write_month_activity('2027-01-01','reading_bingo','January Monthly Bingo','A new chapter begins — 24 prompts and one free square.',$cfg${"mode": "personal", "board_size": 5, "prompts": ["First read of 2027", "A book featuring a secret society", "An author new to you", "A book with a blue cover", "A book from your 2026 TBR", "A powerful female lead", "A 2027 release", "A story involving family secrets", "Start a new series", "A book by a Black author", "A book featuring mythology", "Outside your usual genre", "FREE SPACE", "A book featuring found family", "A book someone recommended", "A character discovering their identity", "A book you've been putting off", "A book featuring forbidden love", "January's Society Selection", "A book with a magical setting", "A book under 300 pages", "A book involving loyalty or betrayal", "A book you've owned for over a year", "A book with gold on its cover", "A book that helps fulfill a 2027 reading goal"], "free_index": 12, "collect_books": true, "instructions": "Select a square, enter the title and author of a qualifying book, and save your mark. Mark the free center square without a book. Fill all 25 squares to complete the board. Your personal reading entries stay private."}$cfg$::jsonb,true);exception when others then raise notice 'reading_bingo January seed skipped: %',sqlerrm;end;
 begin perform public.society_write_month_activity('2027-01-01','alphabet_rush','January Alphabet Rush','Twenty-six letters, one community. Complete up to three rounds.',$cfg${"instructions": "Claim an available letter using a matching book title and author. Ignore A, An and The at the beginning of a title. Only one Bestie can claim each letter in a round. You can contribute multiple letters. Completed rounds unlock the next round, up to three."}$cfg$::jsonb,true);exception when others then raise notice 'alphabet_rush January seed skipped: %',sqlerrm;end;
 begin perform public.society_write_month_activity('2027-01-01','side_quest','January Quest Scroll','Four enchanted quests to begin your 2027 literary journey.',$cfg${"participation_mode": "individual", "missions": [{"id": "927ad647-18e3-58f0-bbfd-01e1d65bb267", "title": "The Reader’s Oath", "desc": "Declare three personal reading intentions for 2027.", "description": "Declare three personal reading intentions for 2027.", "icon": "✦", "mission_type": "goals", "labels": ["My reading intention #1", "My reading intention #2", "My reading intention #3"]}, {"id": "a74a2b6f-1f65-5ce2-a1d9-f0a6fd2a472e", "title": "The Oracle’s Prophecy", "desc": "Choose the answer that feels most like you. Discover your 2027 reader archetype.", "description": "Choose the answer that feels most like you. Discover your 2027 reader archetype.", "icon": "☾", "mission_type": "quiz", "questions": [{"question": "What draws you into a new story?", "options": ["Layers of lore and history", "An unfamiliar world or adventure", "Characters I can connect with"]}, {"question": "Your ideal reading evening?", "options": ["Annotating a thought-provoking novel", "Trying a completely new genre", "Curling up with an emotional favorite"]}, {"question": "Which reading goal calls to you?", "options": ["Explore more ideas and perspectives", "Take chances on unexpected books", "Make more time for stories I love"]}, {"question": "Pick your magical keepsake.", "options": ["An annotated ancient manuscript", "A compass that points to new worlds", "A locket filled with favorite memories"]}], "results": ["The Lorekeeper — you seek knowledge, layers and meaning.", "The Realmwalker — you follow curiosity and discover new literary worlds.", "The Heartbound Reader — stories, relationships and meaningful moments guide you."]}, {"id": "e12fd1e0-d0a4-5f1a-96a6-6be14241dbbc", "title": "The Secret Archives", "desc": "Solve five bookish riddles to unlock the archive. Submit all five answers.", "description": "Solve five bookish riddles to unlock the archive. Submit all five answers.", "icon": "♜", "mission_type": "puzzle", "riddles": [{"question": "I keep your place without reading a single word. What am I?", "answer": "bookmark"}, {"question": "I hold a book together, but I have no bones. What am I?", "answer": "spine"}, {"question": "I divide a story into parts, with a title or number to mark my beginning. What am I?", "answer": "chapter"}, {"question": "I create the words of a story, even when you never meet me. Who am I?", "answer": "author"}, {"question": "A home for countless books, where you can borrow stories and bring them back. What am I?", "answer": "library"}]}, {"id": "14bccadc-d8b7-5929-b5b3-538afcd15e7f", "title": "A Legacy in Pages", "desc": "Choose three meaningful reads: a past favorite, an anticipated read and a book that represents your future self.", "description": "Choose three meaningful reads: a past favorite, an anticipated read and a book that represents your future self.", "icon": "❖", "mission_type": "books", "labels": ["A past favorite", "An anticipated read", "A book for my future self"]}], "stamp_levels": [{"count": 1, "title": "First Quest", "emoji": "✦"}, {"count": 4, "title": "Quest Conqueror", "emoji": "♛"}], "instructions": "Open each of the four quests and submit your own response. Your responses and private diary remain yours; completing the scroll earns recognition and Everglows."}$cfg$::jsonb,true);exception when others then raise notice 'side_quest January seed skipped: %',sqlerrm;end;
end$$;
commit;
select a.title,a.status,a.starts_at at time zone 'America/Chicago' as opens_central,a.ends_at at time zone 'America/Chicago' as closes_central,t.template_key
from public.campus_activities a join public.campus_activity_templates t on t.id=a.template_id
where a.starts_at>=('2027-01-01'::timestamp at time zone 'America/Chicago') and a.starts_at<('2027-02-01'::timestamp at time zone 'America/Chicago') and t.template_key in('reading_bingo','alphabet_rush','side_quest')
order by t.template_key;
