-- Learivo admin center, database side: three small read helpers for the admin screen.
--   am_i_admin()                 the caller's admin role, or null (lets the app show the admin page only to admins)
--   admin_audit_recent(limit)    the newest audit rows (owner, admin, support)
--   admin_student_by_email(mail) a student's id by exact email, so a pilot can be granted (owner, admin); audited
-- Every function checks the caller's role itself. Nothing here can change a policy or read a student's
-- questions, notes or answers.
--
-- Roll back with:
--   drop function public.am_i_admin(); drop function public.admin_audit_recent(integer);
--   drop function public.admin_student_by_email(text);

create function public.am_i_admin()
returns text
language sql stable
security definer
set search_path = ''
as $$ select private.admin_role(auth.uid()) $$;

create function public.admin_audit_recent(p_limit integer)
returns jsonb
language plpgsql stable
security definer
set search_path = ''
as $$
begin
  perform private.require_role(array['owner', 'admin', 'support']);
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', a.id, 'at', a.at, 'action', a.action, 'target', a.target,
      'actor_role', private.admin_role(a.actor), 'after', a.after_value) order by a.id desc), '[]'::jsonb)
    from (select * from private.admin_audit order by id desc limit least(greatest(coalesce(p_limit, 30), 1), 100)) a);
end;
$$;

create function public.admin_student_by_email(p_email text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare u uuid;
begin
  perform private.require_role(array['owner', 'admin']);
  select id into u from auth.users where lower(email) = lower(trim(p_email));
  perform private.audit('student.lookup', coalesce(u::text, 'none'), null, null);
  return u;
end;
$$;

revoke all on function public.am_i_admin() from public, anon;
revoke all on function public.admin_audit_recent(integer) from public, anon;
revoke all on function public.admin_student_by_email(text) from public, anon;
grant execute on function public.am_i_admin() to authenticated;
grant execute on function public.admin_audit_recent(integer) to authenticated;
grant execute on function public.admin_student_by_email(text) to authenticated;
