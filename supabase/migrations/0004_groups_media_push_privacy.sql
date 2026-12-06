-- Stages 5-8: group permissions, media RPC, push tokens, privacy, hardening.

-- ---------- settings columns ----------
alter table public.user_settings
  add column if not exists push_preview boolean not null default true;
alter table public.conversations
  add column if not exists only_admins_post boolean not null default false;

-- ---------- group posting permission ----------
create or replace function public.can_post(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select not coalesce(
    (select c.only_admins_post from conversations c where c.id = cid and c.type = 'group'), false)
  or public.is_conv_admin(cid)
$$;

drop policy if exists messages_insert on public.messages;
create policy messages_insert on public.messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_member(conversation_id)
    and not public.chat_is_blocked(conversation_id)
    and public.can_post(conversation_id)
  );

-- ---------- member roles (owner only) ----------
create or replace function public.set_member_role(cid uuid, target uuid, new_role text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if new_role not in ('admin','member') then raise exception 'invalid role'; end if;
  if not exists (select 1 from conversation_members
                  where conversation_id = cid and user_id = auth.uid() and role = 'owner') then
    raise exception 'only the owner can change roles';
  end if;
  update conversation_members set role = new_role
   where conversation_id = cid and user_id = target and role <> 'owner';
end $$;

-- ---------- owner leaves: transfer ownership or delete empty group ----------
create or replace function public.handle_member_leave() returns trigger
language plpgsql security definer set search_path = public as $$
declare next_owner uuid;
begin
  if not exists (select 1 from conversations where id = old.conversation_id and type = 'group') then
    return old;
  end if;
  if old.role = 'owner' then
    select user_id into next_owner from conversation_members
     where conversation_id = old.conversation_id
     order by (role = 'admin') desc, joined_at asc limit 1;
    if next_owner is null then
      delete from conversations where id = old.conversation_id;
    else
      update conversation_members set role = 'owner'
       where conversation_id = old.conversation_id and user_id = next_owner;
    end if;
  end if;
  return old;
end $$;
drop trigger if exists on_member_leave on public.conversation_members;
create trigger on_member_leave after delete on public.conversation_members
  for each row execute function public.handle_member_leave();

-- ---------- media message (atomic: message + attachment) ----------
-- SECURITY INVOKER: all RLS policies apply to the caller.
create or replace function public.send_media_message(
  p_cid uuid, p_kind text, p_path text, p_name text, p_mime text, p_size bigint,
  p_duration int default null, p_width int default null, p_height int default null,
  p_body text default null, p_reply uuid default null
) returns public.messages
language plpgsql security invoker set search_path = public as $$
declare m public.messages;
begin
  if p_kind not in ('image','video','file','voice') then raise exception 'invalid kind'; end if;
  if p_path not like p_cid::text || '/%' then raise exception 'invalid path'; end if;
  if p_size <= 0 or p_size > 52428800 then raise exception 'invalid size'; end if;
  insert into messages (conversation_id, sender_id, kind, body, reply_to_id)
    values (p_cid, auth.uid(), p_kind, nullif(trim(coalesce(p_body,'')), ''), p_reply)
    returning * into m;
  insert into message_attachments
    (message_id, storage_path, file_name, mime_type, size_bytes, duration_ms, width, height)
    values (m.id, p_path, left(p_name, 200), p_mime, p_size, p_duration, p_width, p_height);
  return m;
end $$;

-- ---------- storage hardening ----------
update storage.buckets set
  file_size_limit = 52428800,
  allowed_mime_types = array[
    'image/jpeg','image/png','image/webp','image/gif',
    'video/mp4','video/quicktime','video/webm',
    'audio/mp4','audio/aac','audio/mpeg','audio/ogg','audio/webm','audio/x-m4a',
    'application/pdf','application/zip','text/plain',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation']
 where id = 'chat-media';
update storage.buckets set
  file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp']
 where id = 'avatars';

-- Avatar visibility follows the owner's privacy setting.
drop policy if exists avatars_read on storage.objects;
create policy avatars_read on storage.objects for select to authenticated using (
  bucket_id = 'avatars' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (
      select 1 from public.user_settings s
       where s.user_id::text = (storage.foldername(name))[1]
         and (
           s.photo_visibility = 'everyone'
           or (s.photo_visibility = 'contacts' and exists (
                select 1 from public.contacts c
                 where c.owner_id = s.user_id and c.contact_id = auth.uid()))
         )
    )
  )
);

-- ---------- push tokens ----------
create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
create index if not exists device_tokens_user_idx on public.device_tokens (user_id);
alter table public.device_tokens enable row level security;
create policy tokens_select_own on public.device_tokens for select to authenticated
  using (user_id = auth.uid());
create policy tokens_delete_own on public.device_tokens for delete to authenticated
  using (user_id = auth.uid());

-- A device token can move between accounts (logout/login), so it is upserted
-- through a definer function instead of direct table writes.
create or replace function public.register_device_token(p_token text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  insert into device_tokens (token, user_id) values (p_token, auth.uid())
  on conflict (token) do update set user_id = auth.uid(), updated_at = now();
end $$;

-- ---------- report rate limit ----------
create or replace function public.rate_limit_reports() returns trigger
language plpgsql as $$
begin
  if (select count(*) from public.reports
       where reporter_id = new.reporter_id and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'rate limit exceeded';
  end if;
  return new;
end $$;
drop trigger if exists reports_rate_limit on public.reports;
create trigger reports_rate_limit before insert on public.reports
  for each row execute function public.rate_limit_reports();

-- ---------- grants ----------
grant execute on function public.set_member_role(uuid, uuid, text) to authenticated;
grant execute on function public.send_media_message(uuid, text, text, text, text, bigint, int, int, int, text, uuid) to authenticated;
grant execute on function public.register_device_token(text) to authenticated;
revoke execute on function public.set_member_role(uuid, uuid, text) from anon;
revoke execute on function public.send_media_message(uuid, text, text, text, text, bigint, int, int, int, text, uuid) from anon;
revoke execute on function public.register_device_token(text) from anon;
