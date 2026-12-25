-- Add private personal reading entries; publish metadata only by explicit member action.
-- Existing shared catalog books, shelves, accounts, progress and reviews are unchanged.
begin;

create table if not exists public.society_personal_books (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id) on delete cascade,
 title text not null check(char_length(btrim(title)) between 1 and 250),
 author text not null check(char_length(btrim(author)) between 1 and 250),
 genre text check(char_length(genre)<=200),
 page_count integer check(page_count between 1 and 100000),
 description text check(char_length(description)<=10000),
 cover_url text check(char_length(cover_url)<=2000 and cover_url ~ '^https://[^[:space:]]+$'),
 shelf_status text not null default 'want_to_read' check(shelf_status in('want_to_read','currently_reading','completed','dnf')),
 pages_read integer not null default 0 check(pages_read between 0 and 100000),
 started_on date, completed_on date,
 rating numeric(2,1) check(rating between 0.5 and 5 and rating*2=trunc(rating*2)),
 review_text text not null default '' check(char_length(review_text)<=5000),
 private_notes text not null default '' check(char_length(private_notes)<=5000),
 has_spoilers boolean not null default false,
 created_at timestamptz not null default now(),updated_at timestamptz not null default now(),
 check(page_count is null or pages_read<=page_count),
 check(started_on is null or completed_on is null or completed_on>=started_on)
);
create unique index if not exists society_personal_book_unique on public.society_personal_books(user_id,lower(btrim(title)),lower(btrim(author)));
create table if not exists public.society_personal_quotes (
 id uuid primary key default gen_random_uuid(),
 book_id uuid not null references public.society_personal_books(id) on delete cascade,
 quote_text text not null check(char_length(btrim(quote_text)) between 1 and 700),
 created_at timestamptz not null default now()
);
alter table public.society_personal_books enable row level security;
alter table public.society_personal_quotes enable row level security;
revoke all on public.society_personal_books,public.society_personal_quotes from public,anon,authenticated;
grant select,insert,update,delete on public.society_personal_books,public.society_personal_quotes to authenticated;
drop policy if exists society_personal_books_owner on public.society_personal_books;
create policy society_personal_books_owner on public.society_personal_books for all to authenticated
 using(user_id=auth.uid() and public.society_approved(auth.uid()))
 with check(user_id=auth.uid() and public.society_approved(auth.uid()));
drop policy if exists society_personal_quotes_owner on public.society_personal_quotes;
create policy society_personal_quotes_owner on public.society_personal_quotes for all to authenticated
 using(public.society_approved(auth.uid()) and exists(select 1 from public.society_personal_books b where b.id=book_id and b.user_id=auth.uid()))
 with check(public.society_approved(auth.uid()) and exists(select 1 from public.society_personal_books b where b.id=book_id and b.user_id=auth.uid()));

-- Publish only book metadata to the existing catalog, reusing a matching title/author
-- if present. Move the private shelf entry to the existing personal shelf in the
-- same transaction. Journal and quotes remain PRIVATE. Never overwrite existing
-- catalog metadata or silently replace another personal shelf/journal.
create or replace function public.society_publish_personal_book(p_personal uuid)
returns uuid language plpgsql security definer set search_path='' as $fn$
declare u uuid:=auth.uid(); b public.society_personal_books%rowtype; target_book uuid; has_journal boolean; typed_shelf public.library_shelves%rowtype;
begin
 if not public.society_approved(u) then raise exception 'Approved membership required'; end if;
 select * into b from public.society_personal_books where id=p_personal and user_id=u for update;
 if not found then raise exception 'Personal book not found';end if;
 perform pg_advisory_xact_lock(hashtextextended('society-personal-book:'||lower(btrim(b.title))||':'||lower(btrim(b.author)),0));
 select id into target_book from public.library_books
 where lower(btrim(title))=lower(btrim(b.title)) and lower(btrim(author))=lower(btrim(b.author)) order by id limit 1;
 if target_book is null then
  insert into public.library_books(title,author,genre,page_count,description,cover_url,created_by)
  values(btrim(b.title),btrim(b.author),nullif(btrim(b.genre),''),b.page_count,nullif(btrim(b.description),''),nullif(btrim(b.cover_url),''),u)
  on conflict do nothing returning id into target_book;
  if target_book is null then
   select id into target_book from public.library_books
   where lower(btrim(title))=lower(btrim(b.title)) and lower(btrim(author))=lower(btrim(b.author)) order by id limit 1;
  end if;
 end if;
 if target_book is null then raise exception 'A catalog conflict prevented sharing. Your personal entry is unchanged.'; end if;
 if exists(select 1 from public.library_shelves where user_id=u and book_id=target_book) then
  raise exception 'This title is already in your personal collection through the Grand Library. Your private entry is unchanged.';
 end if;
 has_journal:=b.rating is not null or nullif(btrim(b.review_text),'') is not null or nullif(btrim(b.private_notes),'') is not null or b.has_spoilers;
 if has_journal and exists(select 1 from public.library_journal_entries where user_id=u and book_id=target_book) then
  raise exception 'You already have a Grimoire entry for this catalog book. Your private entry is unchanged; resolve the duplicate before sharing.';
 end if;
 if exists(select 1 from public.library_books where id=target_book and page_count is not null and page_count<b.pages_read) then
  raise exception 'The matching catalog edition has fewer pages than your saved progress. Your personal entry is unchanged.';
 end if;
 typed_shelf:=jsonb_populate_record(null::public.library_shelves,jsonb_build_object('shelf_status',b.shelf_status));
 insert into public.library_shelves(user_id,book_id,shelf_status,pages_read,started_on,completed_on)
 values(u,target_book,typed_shelf.shelf_status,b.pages_read,b.started_on,b.completed_on);
 if has_journal then
  insert into public.library_journal_entries(user_id,book_id,rating,review_text,private_notes,visibility,has_spoilers,updated_at)
  values(u,target_book,b.rating,b.review_text,b.private_notes,'private',b.has_spoilers,now());
 end if;
 insert into public.library_quotes(user_id,book_id,quote_text,visibility)
 select u,target_book,q.quote_text,'private' from public.society_personal_quotes q where q.book_id=b.id;
 delete from public.society_personal_books where id=b.id and user_id=u;
 return target_book;
end;
$fn$;
revoke all on function public.society_publish_personal_book(uuid) from public,anon,authenticated;
grant execute on function public.society_publish_personal_book(uuid) to authenticated;

-- One-time early launch of the seeded January collection and permanent launch
-- merchandise. Keep all closing dates, quantities, published/draft flags, and
-- the existing two-total / one-physical Central calendar-month limit unchanged.
update public.society_shop_items set opens_at=now()
where id::text like 'bba20270-0000-4000-8000-%'
and kind<>'ticket'
and opens_at='2027-01-01 00:00:00-06'::timestamptz
and now()<opens_at;

notify pgrst,'reload schema';
commit;

select 'Private collection' as item, 'Owner-only personal books and optional Grand Library sharing' as result
union all select 'Early Vault',count(*)::text||' published launch items available' from public.society_shop_items
where id::text like 'bba20270-0000-4000-8000-%' and published and (opens_at is null or opens_at<=now()) and (closes_at is null or now()<closes_at);
