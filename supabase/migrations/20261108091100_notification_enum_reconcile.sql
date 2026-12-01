-- Elevate HR — reconcile a pre-existing notification_type enum.
-- Some starter projects ship a notification_type enum with lowercase labels
-- (order/payment/delivery/system/ai_alert/message). Elevate HR uses the
-- uppercase labels below. ADD VALUE IF NOT EXISTS is idempotent.

alter type public.notification_type add value if not exists 'LEAVE';
alter type public.notification_type add value if not exists 'ATTENDANCE';
alter type public.notification_type add value if not exists 'PERFORMANCE';
alter type public.notification_type add value if not exists 'SYSTEM';
alter type public.notification_type add value if not exists 'CHAT';
alter type public.notification_type add value if not exists 'INFO';

notify pgrst, 'reload schema';
