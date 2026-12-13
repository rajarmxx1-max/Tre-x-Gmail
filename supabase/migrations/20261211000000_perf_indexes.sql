-- =============================================================================
-- Optimasi query untuk banyak pengunjung.
-- Aman dijalankan ulang (if not exists). Tidak mengubah data atau skema lain.
-- =============================================================================

-- Daftar notifikasi member: cg_my_notifications_v2 mengurutkan created_at desc lalu limit 30.
create index if not exists member_notifications_created_idx
  on public.member_notifications (created_at desc);

-- Pengecekan "sudah dibaca" per user: EXISTS (notification_id, user_id).
create index if not exists member_notification_reads_user_idx
  on public.member_notification_reads (user_id, notification_id);

analyze public.member_notifications;
analyze public.member_notification_reads;
