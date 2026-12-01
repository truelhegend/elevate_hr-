-- Elevate HR — shared enum types.
-- Values intentionally match the strings the Flutter client already uses.
-- gen_random_uuid() is built into Postgres 13+, so no extension is required.

create type public.app_role as enum ('EMPLOYEE', 'MANAGER', 'ADMIN', 'CEO');

create type public.leave_status as enum ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');

-- The leave request screen offers Maternity and Unpaid in addition to the four
-- types the old Express API supported. Keep all six so the UI cannot submit a
-- value the database rejects.
create type public.leave_type as enum ('Annual', 'Sick', 'Personal', 'Emergency', 'Maternity', 'Unpaid');

create type public.approval_status as enum ('PENDING', 'APPROVED', 'REJECTED', 'CANCELLED');

create type public.attendance_status as enum ('PRESENT', 'LATE', 'REMOTE', 'ABSENT', 'ON_LEAVE');

create type public.notification_type as enum ('LEAVE', 'ATTENDANCE', 'PERFORMANCE', 'SYSTEM', 'CHAT', 'INFO');
