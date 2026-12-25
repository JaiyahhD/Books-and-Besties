-- Final launch correction: two total monthly purchases, including at most one shipped purchase.
-- Keep the wallet lock, listing checks, idempotency and shipping privacy in the existing RPC.
begin;
do $vault$
declare original text; updated text;
 anchor text:=' select * into i from public.society_shop_items where id=p_item for update;';
 cap text:=' if (select count(*) from public.society_orders where user_id=u and request_month=m and status<>''declined'')>=2 then raise exception ''Two Vault purchases per member per month; pending requests count'';end if;';
begin
 original:=pg_get_functiondef('public.society_checkout(uuid,uuid,jsonb)'::regprocedure);
 if position('Two Vault purchases per member per month' in original)=0 then
  if position(anchor in original)=0 then raise exception 'Checkout has changed; inspect its live definition before patching';end if;
  updated:=replace(original,anchor,cap||chr(10)||anchor);
  execute updated;
 end if;
end
$vault$;
notify pgrst, 'reload schema';
commit;
-- This final result confirms both the checkout gate and each scheduled job.
select 'Vault purchase cap' as item, '2 total / month, maximum 1 shipped' as schedule,
 position('Two Vault purchases per member per month' in pg_get_functiondef('public.society_checkout(uuid,uuid,jsonb)'::regprocedure))>0 as active
union all
select jobname,schedule,active from cron.job
where jobname in ('bestie-society-monthly-crown','bestie-society-monthly-activities','bestie-society-weekly-crown')
order by item;
