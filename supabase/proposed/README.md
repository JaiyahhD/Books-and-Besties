# Bestie Society database activation (verified preflight)

The December 25 preflight confirmed pg_cron, the current Crown constraints
and the exact original book submission function. It also found the original
cross-team leaderboard routines. The activation script now integrates
backward-compatible privacy guards, the verified 1,000-page daily limit,
three-day entry window, duplicate-book checks, leader-on-behalf entries,
and weekly scheduling inside the same transaction. Pre-2027 records retain
their original workflows.

**Do not run the obsolete repository starter schema.** The activation is a
one-time transaction. Prefer a restored test project; verify the recent
database backup and separately back up storage/calendar. Run only
20270101_society_functions.sql in the correct project's SQL Editor as the
database owner. On error, the transaction rolls back; send the exact error
rather than manually running pieces. Do not rerun after a successful activation.
After commit the script returns a plain installation confirmation. The old
separate privacy and scheduler files are superseded.

Verify specific staff accounts and role scopes in the private database. No
staff IDs, staff roster, or identity fingerprints are stored in the repository.
Fulfillment permissions must be granted explicitly to authorized shipping
staff in the database. No administrator inherits shipping-address access
automatically.

The January Society Selection is Immortal Dark. Create a January Crown season
and three teams from High Council → Monthly Crown; assign two approved leaders
to each team before activation. If an old season remains active, complete it
using the legacy admin workflow without deleting its history. Select the
source configs for the three monthly activities and prepare drafts in the new
Enchanted Quarters editor. Inventory must be configured by HQ; physical
orders hold currency until approved, not guaranteed stock.

Core member scores, reports, rewards and shop checkout use server-side
authorization. Existing journal rows retain owner-only RLS; public reviews are
exposed through an explicit projection containing no private notes; new review
forms default to public only for the review itself. A qualifying review is
nonempty, public, and tied to a completed library book. Prior posted reviews
are not automatically backfilled. Activity awards are once per qualifying
source; undo marks/claims do not automatically claw back spent Everglows (HQ
can log a correction). Mystery listings award the configured collectible,
not a random loot draw. Finalization is one-time and awards tied winning
teams and tied highest page counts per team.

**QA still required:** static SQL/JS consistency checks are not a real
Postgres execution, browser test, or security test. Test with two separate
team accounts, logged out, full HQ, and limited HQ. Verify raw old leaderboard
RPCs show only permitted current scores, schedule cadence, 26-letter rounds,
wallet duplicate requests/concurrent stock decisions, caps, shipping
permissions, journal privacy and mobile layouts. Never deploy the branch to
production until these tests are satisfactory.

## Role Desk upgrade (after main activation)
Run 20270102_society_role_desk.sql once after the functional database is installed.
The database owner must separately invoke society_bootstrap_founder with the
verified founder's existing member UUID. No member IDs live in this repository.
The founder account remains a campus admin and receives an explicit fulfillment
scope. The founder is protected against removal. The three title labels are
editable and do not control security. Other approved members can be promoted
in High Council → Role Desk, retaining their current accounts, books and history.

After founder bootstrap, authenticated staff role mutations (including old staff
promotion paths) require founder authorization. Older service-role staff invite
acceptance is not a supported promotion path after this upgrade; promote an
approved member in the Role Desk instead. Other legacy HQ tools still follow
their original membership/moderator policies. The Role Desk's scope checkboxes
enforce access for the new Editions, Activities, Crown, Treasury and Fulfillment
tools. Give fulfillment explicitly only to approved trusted staff.

## January preseason (20270120)
After the existing January Crown and Council migrations, run the latest
`20270120_january_crown_preseason.sql` in the Supabase SQL Editor. It can be
rerun if the earlier manual-reveal version was installed. High Council
assigns Besties to their teams normally; each approved assignment immediately
unlocks its private team roster, dashboard, chat and disabled page-log
preview. No reveal switch, date gate, or finished roster is needed. Removing
an assignment revokes access. Members can acknowledge the Crown rules during
preseason; the existing official-season acknowledgment requirement remains.
The normal monthly scheduler activates a ready season at the first midnight
Central; the database rejects January reading inserts until activation.
Challenge dates and reports are unchanged.

Before relying on this migration in production, verify using separate team
accounts and a Council account: unassigned members cannot enter a team,
each new assignment opens only its own team and chat, removals revoke access,
RPC and direct inserts are rejected before launch, the preview is disabled,
and midnight rollover and challenge deadlines still work.
