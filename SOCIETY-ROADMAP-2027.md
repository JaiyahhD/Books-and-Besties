# The Bestie Society™ Transformation Roadmap

Target: the January 2027 Society launch. Work stays on `2027-makeover` until HQ reviews it. Preserve existing accounts, reading history, membership, and the existing calendar; never reset the production database.

| Chapter | Scope | Current checkpoint |
| --- | --- | --- |
| 01 • The Ancient Archives | Repository audit, database inventory, backups and account preservation | Repository and database inventory reviewed; backup reported by HQ. Restore and pre-launch data verification remain. |
| 02 • The Society Reborn | Logo, crest, permanent aesthetic, typography and mockups | Society visual identity established and approved; polish as needed. |
| 03 • Beyond the Gates | Authentication, Society Induction, account linking and permissions | Existing authentication retained; induction and role tools redesigned. Verify first-login flow, provider configuration, and account linking before launch. |
| 04 • The Grand Unveiling | Society Hall, unified navigation, Monthly Editions and Society Selection | Homepage and edition design approved. January's Legendborn visual edition is separate from the Immortal Dark Society Selection. Verify member and logged-out views. |
| 05 • The Enchanted Trials | Monthly Bingo, Alphabet Rush and Side Quests | Recurring activity management and hub in place; monthly opening schedule and one-time opening bell notice implemented; native themed Bingo, Alphabet Rush and Quest Scroll layouts; HQ previews across months, private individual Bingo/Quests and completion-only Alphabet round progression, January prompts and four interactive quest formats, and Council studio implemented on the branch. Database installation and live member-flow testing remain. |
| 06 • The Battle for the Crown | Monthly Crown, teams, leadership, reports and Team Chambers | Three confirmed January teams, Crown Society rules entrance, one required Oathkeeper with optional second, and one completed/partial reading log per book/month implemented in branch. Apply the migration and confirm teams, rosters, agreement, scoring, privacy and reports; HQ will assign leaders before activation. Monthly rollover now supports advance preparation and automatic Central-time opening; reading closes the penultimate day, leaving the final day for HQ winners/gifting. |
| 07 • The Library of Secrets | My Bookshelf, Literary Vault, Grand Library and Literary Grimoire | Society restyle and staff catalog editing developed; verify book updates, privacy and reading records. |
| 08 • The Society Within | Society Dossier, Bestie Keepsake, Bestie Registry and Hall of Distinction | Registry and recognition design approved. Dossier now includes Enchanted Quarters and the latest Society Bulletin announcement. Profile editing, keepsake and recognition workflows need final verification. |
| 09 • The Council Chambers | High Council, permissions, publishing tools and archives | Role Desk and native Council tools developed; custom roles in a single horizontal strip. Check staff permissions, membership tools, and remaining legacy embedded workspaces. |
| 10 • Whispers of the Society | Society Notices, integrations and The Book of Dates | Notice drawer updated with unread totals, destinations and load-more; original Book of Dates scheduler embedded with separate-tab fallback, preserving events through December 2027. Facebook/Discord optional identity-linking controls implemented but disabled until provider setup and live tests. |
| 11 • Magic in Your Pocket | Installable mobile app, mobile layouts and push notifications | Pocket Edition install guide in navigation and Dossier, mobile quick navigation, safe-area layout, online-only member operations and generic offline fallback implemented. Device installation and responsive acceptance tests remain; background push delivery is not configured. Existing in-app Society Notices are unchanged. |
| 12 • The Final Enchantment | Testing, security, data verification, tutorials and launch | Pending final acceptance testing, security checks, account/data verification, HQ guide and launch approval. |

## Cross-chapter: Everglows & the Gilded Vault

The currency and store workflows are part of the makeover, with earned Everglows, inventory, monthly purchasing rules, physical redemption, domestic shipping and HQ approval. Verify balance, awards, inventory limits, privacy of shipping details, and rejection/refund handling before launch. Everglows remain separate from Crown competition scoring.

## January Monthly Crown

- The Rootbound Royals
- The Bloodmarked Belles
- The Oathbound Oracles
- Leadership: Oathkeepers (one required to activate a team season; second optional). Keep the season upcoming until HQ assigns at least one to each team.
- Crown Society: rules and FAQs available to every approved Bestie, including those not yet assigned.
- Reading logs: one completed or eligible partial log per book per month.
- Score: reading pages plus approved bonus points (published book reviews and game placements); weekly standings, not live rival scores.
- Official gifting, inactivity and withdrawal policy is explained in the Crown Society; HQ handles enforcement.

Database checkpoint: after the previous Council migration, apply `supabase/proposed/20270104_crown_society.sql` using Supabase SQL Editor. It preserves existing season/team records when possible and deliberately skips unfamiliar January team names instead of deleting them. Review the returned lineup and leader counts. Branch implementation is not proof that a live migration or deployment has occurred.

Next database checkpoint: apply `supabase/proposed/20270105_monthly_rollover.sql` after the Crown Society migration. The January reading dates will become Jan 1–30; Jan 31 is winner/assignment day. Cron checks every five minutes including midnight Central, and announces opening only after all three monthly activities are actually open. HQ still finalizes winners and gifting manually. Prior IDs and records are preserved.

Chapter 05 database checkpoint: after monthly rollover, apply `supabase/proposed/20270106_enchanted_trials.sql`. It prepares January’s three scheduled activities if eligible (skips records with existing progress), adds personal Bingo book information and private quest responses, and keeps earlier claims, diaries, reward rules and completed boards. HQ can edit or schedule new months in Enchanted Quarters → Monthly activity studio.

Chapter 10 database checkpoint: apply `supabase/proposed/20270107_society_connections.sql` after the Enchanted Trials migration. Alphabet reservations no longer count until their owner confirms completion. The two social sign-in website flags start disabled; configure the existing Supabase Auth providers and redirect allowlist before the founder enables either. No existing Auth IDs, passwords or calendar events are reset or migrated.

Chapter 11: no database migration is required for the Pocket Edition. Test installation on the published HTTPS preview, not a desktop LAN HTTP address. On iPhone use Safari → Share → Add to Home Screen; on compatible Chrome/Edge use the install control or browser menu. The app uses the existing Auth project. No member pages, API responses or credentials are stored by the service worker. Lock-screen/background push requires separate opt-in subscriptions and a trusted server-side sender with private credentials; this is deliberately not activated by this branch.

Crown Chambers refinement: the shared activity initializer now routes Bingo, Alphabet Rush and Side Quests to their native activity module. Monthly Crown keeps the season lobby, agreement, announcements and weekly reports; assigned Besties have their own team submenu and private team workspace with Overview, Reading Log, Crown Trials and Team Chat tabs. HQ can preview all three team tints and example game tiles using clearly marked sample data without activating January. Install `supabase/proposed/20270108_crown_chambers.sql` to publish season announcements to participants who acknowledged the rules. Crown Trials mechanics/answer validation, scheduling and automated placement scoring are still pending game design approval.

Crown Trials follow-up: install the latest private complete January Crown Trials and Odyssey SQL supplied to HQ after Crown Chambers. It supersedes the earlier private Crown Trials migration; do not upload either SQL to the public repository. January opens three original team trials Jan 1, 9, and 20 at 7 PM Central. The two puzzle trials release one stage daily, with at most two completed stages per Central calendar day. The Odyssey has seven sequential reading destinations with no daily cap; assign teammates, attach unused eligible Crown logs entered after each destination opens, and seal all required missions before the next one unlocks. Literary category requirements use a reader attestation subject to HQ review. All three end on the Crown reading deadline; the final stage ranks teams atomically and awards 300/200/100 points. Approved staff can inspect every team's progress, edit unopened Odyssey destinations and create a future-season Odyssey from the prior template. Live database and browser verification remain required.
