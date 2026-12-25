-- Run AFTER main migration and security review, only if pg_cron is installed.
-- The reporting function itself checks eligibility, season dates and seven-day cadence.
-- Hourly schedule allows Chicago DST without changing the member report date.
select cron.schedule('bestie-society-weekly-crown','5 * * * *','select public.society_publish_due_reports()');
