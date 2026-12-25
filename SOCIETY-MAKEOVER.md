# Bestie Society • 2027 makeover preview

This branch is a staged redesign, not a production release. The existing Supabase
URL, auth accounts, user IDs, tables, storage and existing access checks have not
been changed. Do not merge/deploy to production until the launch checklist below
has been completed.

## This commit
- Society Hall and shared responsive, collapsible navigation; approved Society
  crest/banner and installable web app branding.
- Current Month Edition and Society Selection area. The theme and book pick are
  separate; a selection appears when HQ publishes it through the forthcoming
  edition editor.
- Enchanted Quarters: only Bingo, Alphabet Rush and Side Quest; existing published
  activity records and interaction pages are reused.
- Monthly Crown: load seasons by the current edition date range rather than a
  November name; completed-book entry uses the existing submission RPC.
  No old standings are fetched by the new member screen. Previous records remain
  in the database. The former ranking RPCs and direct legacy routes must still
  be secured before the new season goes live.
- Bookshelf, Dossier, Bestie Registry, Society Notices and High Council navigation
  using the existing session and profile data. Existing library, journal, approval,
  activity and HQ tools remain accessible to authorized accounts.
- The High Council links to the existing calendar app. All its recurring events
  remain there untouched.
- Hall of Distinction and Gilded Vault are interface previews, not live grant or
  redemption systems. Currency balance is only displayed if a wallet RPC exists.

## Required before launch
1. Verify backup and restore coverage for authentication, public data, Supabase
   storage files and the separate Firebase calendar. Never reset existing logins.
2. Test member, pending, staff and admin accounts, password recovery and mobile
   navigation on a branch deploy preview with the existing configuration.
3. Review policies and function grants before adding a protected edition editor,
   season-scoped team scores/weekly report history, two captain assignments,
   team chambers, team bonus points, and restricted cross-team visibility.
   Create the January season with its own three teams; do not overwrite the
   November season. Add multi-round Alphabet Rush and monthly activity setup.
4. Implement server-enforced Everglow awards, idempotent transactions, inventory
   reservations, one physical redemption per calendar month (US domestic only),
   review/reject/release workflow, secure postal details, monthly cutoff and
   permissions. Activate recognition/crests and cosmetic rewards.
5. Confirm which current staff users map to full and limited Council permissions;
   private archival management is Jai/Tricia only. Do not use display names as
   authorization. Verify privacy of private journal notes and member profile edits.
6. Supply the Fable club URL and actual Society Selection. Configure optional
   Facebook/Discord identity linking without creating duplicate existing accounts.
7. Integrate the event calendar only after the separately stored recurring events
   are backed up. Complete first-login induction, PWA installation and mobile QA.

## Functional batch (second commit)
January's confirmed Society Selection, Immortal Dark, is now in the homepage and
the proposed Editions table. New High Council functional tabs and member Vault,
Team Chambers, activity archives, and crests use the proposed backend in
`supabase/proposed/`. Read that directory's README first. No database writes
have been made. Use the read-only preflight and verified test project before
running the migration or privacy gate; the old starter schema must not be run.

## Preflight compatibility patch
The production preflight confirmed the old book rules and pg_cron, and revealed
two unrestricted legacy Crown leaderboard functions. The verified activation
file now includes compatibility guards, same-rule leader submissions, scoped
public reviews and weekly job scheduling in its single transaction. It has
not been executed; use the proposed README and inspect the activation result.
