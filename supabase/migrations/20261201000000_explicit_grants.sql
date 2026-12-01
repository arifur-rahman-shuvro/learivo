-- Explicit table privileges for the API roles.
--
-- The focus and push tables relied on Supabase's default privileges, which
-- a freshly created project does not always have. The restore drill found
-- that on a rebuilt database `authenticated` could not read these tables.
-- Row level security still decides which rows each person can see; this only
-- grants the table-level right that RLS then narrows. Re-running is harmless
-- and production already has these rights.

grant select, insert, delete on public.focus_sessions to authenticated;
grant select, insert, update, delete on public.focus_settings to authenticated;
grant select, insert, update, delete on public.push_subscriptions to authenticated;
grant select, insert, update, delete on public.push_settings to authenticated;
grant select, update on public.push_log to authenticated;

grant select, insert, update, delete on
  public.focus_sessions, public.focus_settings, public.push_subscriptions,
  public.push_settings, public.push_log
  to service_role;
