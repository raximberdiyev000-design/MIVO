-- Xavfsizlik mustahkamlash: ustun darajasidagi huquqlar va qo'shimcha tekshiruvlar.
--
-- RLS faqat QATORLARni cheklaydi. Foydalanuvchi o'z qatorini yangilay olsa,
-- barcha ustunlarni o'zgartira oladi (masalan, conversation_id'ni almashtirib
-- istalgan guruhga qo'shilib olish). Shuning uchun UPDATE huquqini ustunlar
-- bilan cheklaymiz.

-- ---------- conversation_members: faqat shaxsiy bayroqlar ----------
revoke update on public.conversation_members from authenticated, anon;
grant update (is_pinned, is_archived, is_muted) on public.conversation_members to authenticated;
-- A'zo qo'shish faqat (conversation_id, user_id) bilan; rol har doim 'member'.
revoke insert on public.conversation_members from authenticated, anon;
grant insert (conversation_id, user_id) on public.conversation_members to authenticated;

-- ---------- conversations: faqat guruh ma'lumotlari ----------
revoke update on public.conversations from authenticated, anon;
grant update (title, description, avatar_path, only_admins_post) on public.conversations to authenticated;
revoke insert, delete on public.conversations from authenticated, anon;

-- ---------- messages: faqat matn va o'chirish belgisi ----------
revoke update on public.messages from authenticated, anon;
grant update (body, deleted_at) on public.messages to authenticated;
revoke delete on public.messages from authenticated, anon;

-- O'chirilgan xabarning matni doim tozalanadi; o'chirishni bekor qilib bo'lmaydi.
create or replace function public.guard_message_update() returns trigger
language plpgsql as $$
begin
  if new.conversation_id <> old.conversation_id or new.sender_id <> old.sender_id
     or new.kind <> old.kind or new.created_at <> old.created_at then
    raise exception 'immutable message fields';
  end if;
  if old.deleted_at is not null then
    -- O'chirilgan xabarga faqat tizim yangilanishlari (delivered_at) mumkin.
    if new.deleted_at is distinct from old.deleted_at or new.body is distinct from old.body then
      raise exception 'message already deleted';
    end if;
    return new;
  end if;
  if new.deleted_at is not null then
    new.body = '';                 -- mazmun serverdan ham o'chadi
    return new;
  end if;
  if new.body is distinct from old.body then
    if auth.uid() is distinct from old.sender_id then
      raise exception 'only the sender can edit a message';
    end if;
    if old.kind <> 'text' then
      raise exception 'only text messages can be edited';
    end if;
    new.edited_at = now();
  end if;
  return new;
end $$;

-- ---------- profiles: telefon va id o'zgarmas ----------
revoke update on public.profiles from authenticated, anon;
grant update (username, display_name, bio, avatar_path) on public.profiles to authenticated;
revoke insert on public.profiles from authenticated, anon;
grant insert (id, username, display_name, bio, avatar_path) on public.profiles to authenticated;
revoke delete on public.profiles from authenticated, anon;

-- ---------- user_presence / user_settings: faqat o'z ustunlari ----------
revoke delete on public.user_presence from authenticated, anon;
revoke delete on public.user_settings from authenticated, anon;

-- ---------- qo'shimchalar: fayl yo'li shu suhbatniki bo'lishi shart ----------
drop policy if exists attach_insert on public.message_attachments;
create policy attach_insert on public.message_attachments for insert to authenticated with check (
  exists (
    select 1 from public.messages m
     where m.id = message_id
       and m.sender_id = auth.uid()
       and message_attachments.storage_path like m.conversation_id::text || '/%'
  )
);
-- Qo'shimcha o'zgarmas.
revoke update, delete on public.message_attachments from authenticated, anon;

-- ---------- reaksiyalar: o'zgartirib bo'lmaydi (faqat qo'shish/o'chirish) ----------
revoke update on public.message_reactions from authenticated, anon;

-- ---------- hisobotlar: yozish-faqat ----------
revoke update, delete on public.reports from authenticated, anon;

-- ---------- storage: o'zi yuklagan faylni o'chirish (xato bo'lganda tozalash uchun) ----------
drop policy if exists media_delete_own on storage.objects;
create policy media_delete_own on storage.objects for delete to authenticated
  using (bucket_id = 'chat-media' and owner_id = auth.uid()::text);

-- ---------- anon rolidan hamma narsani olib tashlash ----------
revoke all on all tables in schema public from anon;
revoke all on all functions in schema public from anon;
