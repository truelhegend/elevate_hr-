-- Chat attachments.
--
-- Messages can carry one uploaded file. The bytes live in the private
-- `chat-attachments` Storage bucket at `<room_id>/<object-name>`; the message
-- row keeps the metadata so it can be rendered and signed on read.
--
-- Idempotent: safe to re-run from the Supabase SQL editor.

alter table public.chat_messages
  add column if not exists attachment_path text,
  add column if not exists attachment_name text,
  add column if not exists attachment_size bigint,
  add column if not exists attachment_mime text;

-- The client inserts messages with these columns, so grant them explicitly
-- (the table already grants the other insertable columns).
grant insert (
  room_id,
  sender_id,
  content,
  type,
  attachment_path,
  attachment_name,
  attachment_size,
  attachment_mime
) on public.chat_messages to authenticated;

-- Private bucket; 25 MB hard limit per object.
insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-attachments', 'chat-attachments', false, 26214400)
on conflict (id) do update
  set public = false,
      file_size_limit = 26214400;

-- Only members of the room whose id is the first path segment may upload or
-- read. The CASE avoids casting a malformed path to uuid.
drop policy if exists chat_attachments_insert on storage.objects;

create policy chat_attachments_insert on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'chat-attachments'
    and public.is_chat_member(
      case
        when (storage.foldername(name))[1] ~*
          '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          then ((storage.foldername(name))[1])::uuid
      end
    )
  );

drop policy if exists chat_attachments_select on storage.objects;

create policy chat_attachments_select on storage.objects
  for select to authenticated
  using (
    bucket_id = 'chat-attachments'
    and public.is_chat_member(
      case
        when (storage.foldername(name))[1] ~*
          '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
          then ((storage.foldername(name))[1])::uuid
      end
    )
  );
