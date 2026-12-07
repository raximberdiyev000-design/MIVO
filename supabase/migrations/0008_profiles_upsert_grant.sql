-- PostgREST upsert (ON CONFLICT DO UPDATE) also sets "id = excluded.id", so UPDATE on id is required.
-- Safe: RLS policy profiles_update_own forces id = auth.uid() before and after the update.
grant update (id) on public.profiles to authenticated;
