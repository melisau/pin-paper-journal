-- Self-service account deletion (required by Google Play and good practice).
--
-- Order matters because encrypted journal content lives in two places:
--   1. The client removes every journal through delete_encrypted_journal_with_cleanup
--      and then deletes the queued Storage files (the Storage API frees the real bytes).
--   2. Only when no media and no cleanup job is left may this function remove the
--      auth user. Every public table references auth.users with ON DELETE CASCADE,
--      so the key bundle, journals, pages and asset rows go with it.
create function public.delete_own_account()
returns void language plpgsql security definer set search_path = public, auth, storage
as $$
declare
  user_id uuid := (select auth.uid());
begin
  if user_id is null then raise exception 'account_not_accessible'; end if;
  -- Same per-account lock as page saves and uploads: nothing may write during deletion.
  perform pg_advisory_xact_lock(hashtextextended(user_id::text, 7193));
  if exists (select 1 from public.pending_journal_asset_deletions where owner_id = user_id) then
    raise exception 'account_cleanup_pending';
  end if;
  if exists (select 1 from storage.objects o
             where o.bucket_id = 'encrypted-journal-assets' and (storage.foldername(o.name))[1] = user_id::text) then
    raise exception 'account_media_remaining';
  end if;
  delete from auth.users where id = user_id;
end;
$$;
revoke all on function public.delete_own_account() from public, anon;
grant execute on function public.delete_own_account() to authenticated;
