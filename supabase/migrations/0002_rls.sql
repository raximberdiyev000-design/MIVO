-- Row Level Security for every table + private storage policies.

-- ---------- helper functions (security definer avoids RLS recursion) ----------
create or replace function public.is_member(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from conversation_members
                  where conversation_id = cid and user_id = auth.uid())
$$;

create or replace function public.is_conv_admin(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from conversation_members
                  where conversation_id = cid and user_id = auth.uid()
                    and role in ('owner','admin'))
$$;

create or replace function public.is_blocked_between(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from blocked_users
                  where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a))
$$;

-- True if the other participant of a private chat has blocked/been blocked by caller
create or replace function public.chat_is_blocked(cid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from conversations c
      join conversation_members o on o.conversation_id = c.id and o.user_id <> auth.uid()
     where c.id = cid and c.type = 'private'
       and public.is_blocked_between(auth.uid(), o.user_id))
$$;

-- ---------- profiles ----------
alter table public.profiles enable row level security;
-- Any signed-in user may read profiles (for search), but the phone column is revoked below.
create policy profiles_select on public.profiles for select to authenticated using (true);
create policy profiles_update_own on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
-- A column REVOKE has no effect while a table-level grant exists, so revoke the
-- table grant and re-grant only the non-sensitive columns.
revoke select on public.profiles from anon, authenticated;
grant select (id, username, display_name, bio, avatar_path, created_at, updated_at)
  on public.profiles to authenticated;
-- Owner reads their own phone via auth.users / session instead of this column.

-- ---------- user_settings ----------
alter table public.user_settings enable row level security;
create policy settings_own on public.user_settings for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- user_presence ----------
alter table public.user_presence enable row level security;
create policy presence_select on public.user_presence for select to authenticated using (
  user_id = auth.uid()
  or (
    not public.is_blocked_between(auth.uid(), user_id)
    and exists (select 1 from user_settings s where s.user_id = user_presence.user_id and s.show_online)
  )
);
create policy presence_upsert_own on public.user_presence for insert to authenticated
  with check (user_id = auth.uid());
create policy presence_update_own on public.user_presence for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------- conversations ----------
alter table public.conversations enable row level security;
create policy conv_select on public.conversations for select to authenticated
  using (public.is_member(id));
create policy conv_update_admin on public.conversations for update to authenticated
  using (type = 'group' and public.is_conv_admin(id))
  with check (type = 'group' and public.is_conv_admin(id));
-- Inserts happen through create_group / get_or_create_private_chat (security definer).

-- ---------- conversation_members ----------
alter table public.conversation_members enable row level security;
create policy members_select on public.conversation_members for select to authenticated
  using (public.is_member(conversation_id));
-- Users update only their own flags (pin/archive/mute/last_read_at)
create policy members_update_own on public.conversation_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and role = (
    select role from conversation_members x
     where x.conversation_id = conversation_members.conversation_id and x.user_id = auth.uid()));
-- Admins add members to groups only
create policy members_insert_admin on public.conversation_members for insert to authenticated
  with check (
    public.is_conv_admin(conversation_id)
    and exists (select 1 from conversations c where c.id = conversation_id and c.type = 'group')
    and not public.is_blocked_between(auth.uid(), user_id)
  );
-- Leave group yourself, or admins remove non-owners
create policy members_delete on public.conversation_members for delete to authenticated
  using (
    exists (select 1 from conversations c where c.id = conversation_id and c.type = 'group')
    and (
      user_id = auth.uid()
      or (public.is_conv_admin(conversation_id) and role <> 'owner')
    )
  );

-- ---------- messages ----------
alter table public.messages enable row level security;
create policy messages_select on public.messages for select to authenticated
  using (public.is_member(conversation_id));
create policy messages_insert on public.messages for insert to authenticated
  with check (
    sender_id = auth.uid()
    and public.is_member(conversation_id)
    and not public.chat_is_blocked(conversation_id)
  );
-- Edit / soft-delete own messages; admins may soft-delete in groups
create policy messages_update_own on public.messages for update to authenticated
  using (sender_id = auth.uid() and public.is_member(conversation_id))
  with check (sender_id = auth.uid());
create policy messages_update_admin_delete on public.messages for update to authenticated
  using (public.is_conv_admin(conversation_id)) with check (public.is_conv_admin(conversation_id));
-- No hard deletes from clients.

-- ---------- message_attachments ----------
alter table public.message_attachments enable row level security;
create policy attach_select on public.message_attachments for select to authenticated using (
  exists (select 1 from messages m where m.id = message_id and public.is_member(m.conversation_id)));
create policy attach_insert on public.message_attachments for insert to authenticated with check (
  exists (select 1 from messages m where m.id = message_id and m.sender_id = auth.uid()));

-- ---------- message_reactions ----------
alter table public.message_reactions enable row level security;
create policy react_select on public.message_reactions for select to authenticated using (
  exists (select 1 from messages m where m.id = message_id and public.is_member(m.conversation_id)));
create policy react_insert on public.message_reactions for insert to authenticated with check (
  user_id = auth.uid()
  and exists (select 1 from messages m where m.id = message_id and public.is_member(m.conversation_id)));
create policy react_delete on public.message_reactions for delete to authenticated
  using (user_id = auth.uid());

-- ---------- contacts ----------
alter table public.contacts enable row level security;
create policy contacts_own on public.contacts for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- ---------- blocked_users ----------
alter table public.blocked_users enable row level security;
create policy blocks_select on public.blocked_users for select to authenticated
  using (blocker_id = auth.uid());
create policy blocks_insert on public.blocked_users for insert to authenticated
  with check (blocker_id = auth.uid());
create policy blocks_delete on public.blocked_users for delete to authenticated
  using (blocker_id = auth.uid());

-- ---------- reports (write-only for users) ----------
alter table public.reports enable row level security;
create policy reports_insert on public.reports for insert to authenticated
  with check (reporter_id = auth.uid());
create policy reports_select_own on public.reports for select to authenticated
  using (reporter_id = auth.uid());

-- ---------- storage (private buckets, signed URLs only) ----------
insert into storage.buckets (id, name, public, file_size_limit) values
  ('avatars', 'avatars', false, 5242880),
  ('chat-media', 'chat-media', false, 52428800)
on conflict (id) do nothing;

-- avatars: path = '<user_id>/<file>'. Owner writes; signed-in users read.
create policy avatars_read on storage.objects for select to authenticated
  using (bucket_id = 'avatars');
create policy avatars_write on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_update on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy avatars_delete on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- chat-media: path = '<conversation_id>/<file>'. Only members read/write.
create policy media_read on storage.objects for select to authenticated using (
  bucket_id = 'chat-media' and public.is_member(((storage.foldername(name))[1])::uuid));
create policy media_write on storage.objects for insert to authenticated with check (
  bucket_id = 'chat-media' and public.is_member(((storage.foldername(name))[1])::uuid));
