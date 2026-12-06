-- MIVO schema: tables, indexes, triggers. RLS lives in 0002_rls.sql.
create extension if not exists pgcrypto;

-- ---------- helpers ----------
create or replace function public.set_updated_at() returns trigger
language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- ---------- profiles ----------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique check (username ~ '^[a-z0-9_]{3,32}$'),
  display_name text not null default '' check (char_length(display_name) <= 64),
  bio text not null default '' check (char_length(bio) <= 300),
  avatar_path text,
  phone text,                       -- private: never exposed by RLS to others
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index profiles_username_trgm on public.profiles (lower(username));
create index profiles_display_name_idx on public.profiles (lower(display_name));
create trigger profiles_updated before update on public.profiles
  for each row execute function public.set_updated_at();

-- Public-safe view (no phone). Security invoker so RLS applies.
create view public.public_profiles with (security_invoker = true) as
  select id, username, display_name, bio, avatar_path from public.profiles;

-- ---------- user_settings ----------
create table public.user_settings (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  show_online boolean not null default true,
  show_last_seen boolean not null default true,
  photo_visibility text not null default 'everyone'
    check (photo_visibility in ('everyone','contacts','nobody')),
  notifications_enabled boolean not null default true,
  language text not null default 'en',
  updated_at timestamptz not null default now()
);
create trigger user_settings_updated before update on public.user_settings
  for each row execute function public.set_updated_at();

-- ---------- conversations ----------
create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  type text not null check (type in ('private','group')),
  title text check (char_length(title) <= 64),
  description text check (char_length(description) <= 300),
  avatar_path text,
  created_by uuid references public.profiles(id) on delete set null,
  last_message_id uuid,
  last_message_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index conversations_last_msg_idx on public.conversations (last_message_at desc);
create trigger conversations_updated before update on public.conversations
  for each row execute function public.set_updated_at();

-- ---------- conversation_members ----------
create table public.conversation_members (
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','member')),
  is_pinned boolean not null default false,
  is_archived boolean not null default false,
  is_muted boolean not null default false,
  last_read_at timestamptz not null default 'epoch',
  joined_at timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
create index conversation_members_user_idx on public.conversation_members (user_id);

-- ---------- messages ----------
create table public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null default 'text' check (kind in ('text','image','video','file','voice','system')),
  body text check (char_length(body) <= 4000),
  reply_to_id uuid references public.messages(id) on delete set null,
  edited_at timestamptz,
  deleted_at timestamptz,            -- soft delete ("delete for everyone")
  delivered_at timestamptz,
  created_at timestamptz not null default now(),
  check (kind <> 'text' or body is not null)
);
-- keyset pagination: where conversation_id = $1 and (created_at, id) < ($2, $3) order by created_at desc, id desc
create index messages_conv_created_idx on public.messages (conversation_id, created_at desc, id desc);

alter table public.conversations
  add constraint conversations_last_message_fk
  foreign key (last_message_id) references public.messages(id) on delete set null;

-- ---------- message_attachments ----------
create table public.message_attachments (
  id uuid primary key default gen_random_uuid(),
  message_id uuid not null references public.messages(id) on delete cascade,
  storage_path text not null,
  file_name text not null,
  mime_type text not null,
  size_bytes bigint not null check (size_bytes > 0 and size_bytes <= 52428800), -- 50 MB
  duration_ms integer,
  width integer,
  height integer,
  created_at timestamptz not null default now()
);
create index message_attachments_msg_idx on public.message_attachments (message_id);

-- ---------- message_reactions ----------
create table public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 16),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id, emoji)
);

-- ---------- contacts / blocks ----------
create table public.contacts (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  contact_id uuid not null references public.profiles(id) on delete cascade,
  nickname text check (char_length(nickname) <= 64),
  created_at timestamptz not null default now(),
  primary key (owner_id, contact_id),
  check (owner_id <> contact_id)
);

create table public.blocked_users (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

-- ---------- reports ----------
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_user_id uuid references public.profiles(id) on delete set null,
  message_id uuid references public.messages(id) on delete set null,
  reason text not null check (char_length(reason) between 3 and 500),
  status text not null default 'open' check (status in ('open','reviewed','dismissed')),
  created_at timestamptz not null default now(),
  check (reported_user_id is not null or message_id is not null)
);

-- ---------- user_presence ----------
create table public.user_presence (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  is_online boolean not null default false,
  last_seen_at timestamptz not null default now()
);

-- ---------- triggers ----------
-- New auth user -> profile + settings + presence
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, phone) values (new.id, new.phone);
  insert into public.user_settings (user_id) values (new.id);
  insert into public.user_presence (user_id) values (new.id);
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Keep conversation last_message in sync
create or replace function public.touch_conversation() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update public.conversations
     set last_message_id = new.id, last_message_at = new.created_at
   where id = new.conversation_id;
  return new;
end $$;
create trigger messages_touch_conversation after insert on public.messages
  for each row execute function public.touch_conversation();

-- Only allow editing body/edited_at/deleted_at; stamp edited_at
create or replace function public.guard_message_update() returns trigger
language plpgsql as $$
begin
  if new.conversation_id <> old.conversation_id or new.sender_id <> old.sender_id
     or new.kind <> old.kind or new.created_at <> old.created_at then
    raise exception 'immutable message fields';
  end if;
  if new.body is distinct from old.body and new.deleted_at is null then
    new.edited_at = now();
  end if;
  return new;
end $$;
create trigger messages_guard before update on public.messages
  for each row execute function public.guard_message_update();

-- Simple rate limit: max 30 messages per 10 seconds per sender
create or replace function public.rate_limit_messages() returns trigger
language plpgsql as $$
begin
  if (select count(*) from public.messages
       where sender_id = new.sender_id and created_at > now() - interval '10 seconds') >= 30 then
    raise exception 'rate limit exceeded';
  end if;
  return new;
end $$;
create trigger messages_rate_limit before insert on public.messages
  for each row execute function public.rate_limit_messages();

-- ---------- RPCs ----------
-- Unread counts per conversation for the caller
create or replace function public.unread_counts()
returns table (conversation_id uuid, unread bigint)
language sql stable security invoker as $$
  select m.conversation_id, count(*)
    from public.messages m
    join public.conversation_members cm
      on cm.conversation_id = m.conversation_id and cm.user_id = auth.uid()
   where m.created_at > cm.last_read_at and m.sender_id <> auth.uid() and m.deleted_at is null
   group by m.conversation_id
$$;

-- Find or create a private chat with another user (rejects blocked pairs)
create or replace function public.get_or_create_private_chat(other uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cid uuid;
begin
  if me is null then raise exception 'not authenticated'; end if;
  if other = me then raise exception 'cannot chat with yourself'; end if;
  if exists (select 1 from blocked_users
              where (blocker_id = other and blocked_id = me)
                 or (blocker_id = me and blocked_id = other)) then
    raise exception 'blocked';
  end if;
  select c.id into cid from conversations c
    join conversation_members a on a.conversation_id = c.id and a.user_id = me
    join conversation_members b on b.conversation_id = c.id and b.user_id = other
   where c.type = 'private' limit 1;
  if cid is null then
    insert into conversations (type, created_by) values ('private', me) returning id into cid;
    insert into conversation_members (conversation_id, user_id, role) values (cid, me, 'member'), (cid, other, 'member');
  end if;
  return cid;
end $$;

-- Create a group; creator becomes owner
create or replace function public.create_group(p_title text, p_description text, p_members uuid[])
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cid uuid; m uuid;
begin
  if me is null then raise exception 'not authenticated'; end if;
  if char_length(coalesce(trim(p_title),'')) = 0 then raise exception 'title required'; end if;
  insert into conversations (type, title, description, created_by)
    values ('group', trim(p_title), p_description, me) returning id into cid;
  insert into conversation_members (conversation_id, user_id, role) values (cid, me, 'owner');
  foreach m in array coalesce(p_members, '{}') loop
    if m <> me then
      insert into conversation_members (conversation_id, user_id) values (cid, m) on conflict do nothing;
    end if;
  end loop;
  return cid;
end $$;

-- Realtime
alter publication supabase_realtime add table
  public.messages, public.message_reactions, public.conversation_members,
  public.conversations, public.user_presence;
