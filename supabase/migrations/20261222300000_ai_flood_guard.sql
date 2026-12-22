-- Hardening: a signed-in student who keeps sending requests that are refused (limit reached, pool closed)
-- used to leave one database row per attempt. Now, after 60 refused attempts in an hour, further attempts are
-- answered "too_many_attempts" without storing anything. The real quota logic is unchanged: it moved, as it
-- was, to private.ai_reserve_core, and the public function checks the flood guard first.
--
-- Roll back with:
--   drop function public.ai_reserve(uuid, uuid, text, integer, uuid);
--   alter function private.ai_reserve_core(uuid, uuid, text, integer, uuid) set schema public;
--   alter function public.ai_reserve_core(uuid, uuid, text, integer, uuid) rename to ai_reserve;
--   drop index private.ai_reservations_refused;

create index ai_reservations_refused on private.ai_reservations (user_id, created_at) where status = 'refused';

alter function public.ai_reserve(uuid, uuid, text, integer, uuid) rename to ai_reserve_core;
alter function public.ai_reserve_core(uuid, uuid, text, integer, uuid) set schema private;

create function public.ai_reserve(
  p_user uuid, p_request_id uuid, p_feature text, p_est_tokens integer, p_model uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- A request already seen keeps its stored answer (idempotency), so only new ids count here.
  if not exists (select 1 from private.ai_reservations where user_id = p_user and request_id = p_request_id)
     and (select count(*) from private.ai_reservations
           where user_id = p_user and status = 'refused' and created_at > now() - interval '1 hour') >= 60 then
    return jsonb_build_object('ok', false, 'state', 'refused', 'reason', 'too_many_attempts');
  end if;
  return private.ai_reserve_core(p_user, p_request_id, p_feature, p_est_tokens, p_model);
end;
$$;

revoke all on function public.ai_reserve(uuid, uuid, text, integer, uuid) from public, anon, authenticated;
grant execute on function public.ai_reserve(uuid, uuid, text, integer, uuid) to service_role;
revoke all on function private.ai_reserve_core(uuid, uuid, text, integer, uuid) from public, anon, authenticated;
