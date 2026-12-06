-- Stage 3/4 additions: profile insert policy, chat list + read/delivery RPCs.

-- Allow a user to create their own profile row (normally created by trigger).
create policy profiles_insert_own on public.profiles for insert to authenticated
  with check (id = auth.uid());

-- Case-insensitive uniqueness is guaranteed because usernames are constrained to
-- lowercase by the CHECK in 0001 and the unique index on username.

-- ---------- chat list ----------
create or replace function public.get_chat_list(p_conversation uuid default null)
returns table (
  conversation_id uuid, type text, title text, avatar_path text,
  other_user_id uuid, other_username text, other_display_name text, other_avatar_path text,
  last_message_id uuid, last_message_body text, last_message_kind text,
  last_message_sender uuid, last_message_at timestamptz, last_message_deleted boolean,
  unread bigint, is_pinned boolean, is_archived boolean, is_muted boolean
)
language sql stable security definer set search_path = public as $$
  select c.id, c.type, c.title, c.avatar_path,
         o.user_id, p.username, p.display_name, p.avatar_path,
         m.id, m.body, m.kind, m.sender_id, c.last_message_at, (m.deleted_at is not null),
         (select count(*) from public.messages x
           where x.conversation_id = c.id
             and x.created_at > cm.last_read_at
             and x.sender_id <> auth.uid()
             and x.deleted_at is null),
         cm.is_pinned, cm.is_archived, cm.is_muted
    from public.conversation_members cm
    join public.conversations c on c.id = cm.conversation_id
    left join public.conversation_members o
      on c.type = 'private' and o.conversation_id = c.id and o.user_id <> auth.uid()
    left join public.profiles p on p.id = o.user_id
    left join public.messages m on m.id = c.last_message_id
   where cm.user_id = auth.uid()
     and (p_conversation is null or c.id = p_conversation)
   order by cm.is_pinned desc, c.last_message_at desc
$$;

-- ---------- read / delivery ----------
-- Mark everything in a conversation as read (server clock) and delivered.
create or replace function public.mark_read(cid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_member(cid) then raise exception 'not a member'; end if;
  update public.conversation_members
     set last_read_at = now()
   where conversation_id = cid and user_id = auth.uid();
  update public.messages
     set delivered_at = now()
   where conversation_id = cid and sender_id <> auth.uid() and delivered_at is null;
end $$;

-- Mark incoming messages in all my conversations as delivered.
create or replace function public.mark_all_delivered() returns void
language sql security definer set search_path = public as $$
  update public.messages m
     set delivered_at = now()
   where m.delivered_at is null
     and m.sender_id <> auth.uid()
     and m.conversation_id in (
       select conversation_id from public.conversation_members where user_id = auth.uid());
$$;

-- Tighten message updates: only the sender may change the body (edit); anyone
-- else with update rights (group admins) may only soft-delete.
create or replace function public.guard_message_update() returns trigger
language plpgsql as $$
begin
  if new.conversation_id <> old.conversation_id or new.sender_id <> old.sender_id
     or new.kind <> old.kind or new.created_at <> old.created_at then
    raise exception 'immutable message fields';
  end if;
  if new.body is distinct from old.body and new.deleted_at is null then
    if auth.uid() is distinct from old.sender_id then
      raise exception 'only the sender can edit a message';
    end if;
    new.edited_at = now();
  end if;
  return new;
end $$;

grant execute on function public.get_chat_list(uuid) to authenticated;
grant execute on function public.mark_read(uuid) to authenticated;
grant execute on function public.mark_all_delivered() to authenticated;
grant execute on function public.get_or_create_private_chat(uuid) to authenticated;
grant execute on function public.create_group(text, text, uuid[]) to authenticated;
revoke execute on function public.get_chat_list(uuid) from anon;
revoke execute on function public.mark_read(uuid) from anon;
revoke execute on function public.mark_all_delivered() from anon;
revoke execute on function public.get_or_create_private_chat(uuid) from anon;
revoke execute on function public.create_group(text, text, uuid[]) from anon;
