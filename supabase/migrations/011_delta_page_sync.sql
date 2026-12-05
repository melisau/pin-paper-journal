-- Delta save: send only changed encrypted pages plus the full ordered id list.
-- Same lock + revision check as sync_encrypted_pages; the old RPC stays for
-- first saves, new journals and the mobile app.
create function public.sync_encrypted_pages_delta_cas(
  p_journal_id uuid, p_changed jsonb, p_order jsonb, p_expected_revision integer
)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  current_user_id uuid := (select auth.uid());
  current_revision integer;
  page_record record;
  order_count integer;
begin
  select content_revision into current_revision from public.journals
  where id = p_journal_id and owner_id = current_user_id for update;
  if not found or current_user_id is null then
    raise exception 'journal_not_accessible';
  end if;
  if p_expected_revision is null or p_expected_revision <> current_revision then
    raise exception using message = 'journal_revision_conflict', errcode = 'P0001';
  end if;
  if p_order is null or jsonb_typeof(p_order) <> 'array' or jsonb_array_length(p_order) > 500
    or p_changed is null or jsonb_typeof(p_changed) <> 'array' or jsonb_array_length(p_changed) > jsonb_array_length(p_order) then
    raise exception 'invalid_page_batch';
  end if;
  order_count := jsonb_array_length(p_order);
  if exists (select 1 from jsonb_array_elements(p_order) e where jsonb_typeof(e) <> 'string')
    or exists (select 1 from jsonb_array_elements(p_changed) e where jsonb_typeof(e) <> 'object') then
    raise exception 'invalid_page_record';
  end if;
  if (select count(distinct v) from jsonb_array_elements_text(p_order) v) <> order_count
    or (select count(distinct x.id) from jsonb_to_recordset(p_changed) as x(id uuid)) <> jsonb_array_length(p_changed)
    or exists (select 1 from jsonb_to_recordset(p_changed) as x(id uuid, encrypted_payload jsonb)
      where x.id is null or x.encrypted_payload is null or not (p_order ? x.id::text))
    or exists (select 1 from jsonb_array_elements_text(p_order) v(id)
      where not (p_changed @> jsonb_build_array(jsonb_build_object('id', v.id)))
        and not exists (select 1 from public.pages p where p.id = v.id::uuid and p.journal_id = p_journal_id and p.owner_id = current_user_id))
    or exists (select 1 from jsonb_to_recordset(p_changed) as x(id uuid) join public.pages p on p.id = x.id
      where p.journal_id <> p_journal_id or p.owner_id <> current_user_id) then
    raise exception 'invalid_page_record';
  end if;

  update public.pages set position = position + 1000000 where journal_id = p_journal_id;
  update public.pages p set position = o.ord - 1
    from jsonb_array_elements_text(p_order) with ordinality as o(id, ord)
    where p.journal_id = p_journal_id and p.id = o.id::uuid;
  for page_record in
    select x.id, x.encrypted_payload, o.ord - 1 as position
    from jsonb_to_recordset(p_changed) as x(id uuid, encrypted_payload jsonb)
    join jsonb_array_elements_text(p_order) with ordinality as o(id, ord) on o.id::uuid = x.id
  loop
    insert into public.pages(id, journal_id, owner_id, encrypted_payload, position, updated_at)
    values(page_record.id, p_journal_id, current_user_id, page_record.encrypted_payload, page_record.position, now())
    on conflict(id) do update set encrypted_payload = excluded.encrypted_payload, position = excluded.position, updated_at = now()
      where pages.journal_id = p_journal_id and pages.owner_id = current_user_id;
    if not found then raise exception 'invalid_page_record'; end if;
  end loop;
  delete from public.pages p where p.journal_id = p_journal_id
    and not exists (select 1 from jsonb_array_elements_text(p_order) v(id) where v.id::uuid = p.id);
  update public.journals set content_revision = current_revision + 1, updated_at = now() where id = p_journal_id;
  return current_revision + 1;
end;
$$;

revoke all on function public.sync_encrypted_pages_delta_cas(uuid, jsonb, jsonb, integer) from public, anon, authenticated;

-- Public entry point: same size and account-quota guards as sync_encrypted_pages.
create function public.sync_encrypted_pages_delta(
  p_journal_id uuid, p_changed jsonb, p_order jsonb, p_expected_revision integer
)
returns integer language plpgsql security definer set search_path = public, storage
as $$
declare
  user_id uuid := (select auth.uid());
  next_revision integer;
  previous_bytes bigint;
  next_bytes bigint;
begin
  if user_id is null then raise exception 'journal_not_accessible'; end if;
  if p_changed is null or jsonb_typeof(p_changed) <> 'array' or jsonb_array_length(p_changed) > 500 then
    raise exception 'invalid_page_batch';
  end if;
  if octet_length(p_changed::text) > 8 * 1024 * 1024 then raise exception 'page_batch_too_large'; end if;
  if exists (
    select 1 from jsonb_to_recordset(p_changed) as x(encrypted_payload jsonb)
    where jsonb_typeof(x.encrypted_payload) <> 'object'
      or octet_length(x.encrypted_payload::text) > 2 * 1024 * 1024
  ) then raise exception 'page_payload_too_large'; end if;

  perform pg_advisory_xact_lock(hashtextextended(user_id::text, 7193));
  previous_bytes := public.journal_account_used_bytes(user_id);
  next_revision := public.sync_encrypted_pages_delta_cas(p_journal_id, p_changed, p_order, p_expected_revision);
  next_bytes := public.journal_account_used_bytes(user_id);
  if next_bytes > 250 * 1024 * 1024 and next_bytes > previous_bytes then raise exception 'encrypted_storage_quota_exceeded'; end if;
  return next_revision;
end;
$$;
revoke all on function public.sync_encrypted_pages_delta(uuid, jsonb, jsonb, integer) from public, anon;
grant execute on function public.sync_encrypted_pages_delta(uuid, jsonb, jsonb, integer) to authenticated;
