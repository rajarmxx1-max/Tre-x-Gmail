import { rpc } from './rpc';

export type AdminUser = {
  id: string;
  email: string;
  username: string;
  dana: string;
  balance: number;
  blocked: boolean;
  rejected_count: number;
  photo: string;
  created_at: string;
  last_device_fp: string | null;
  last_device_label: string | null;
};

export type AdminSubmission = {
  id: string;
  user_id: string | null;
  user_email: string;
  username: string;
  email: string;
  type: string;
  price: number;
  status: string;
  reason: string | null;
  password_used: string;
  date_label: string;
  created_at: string;
};

export type AdminWithdrawal = {
  id: string;
  user_email: string;
  username: string;
  method: string;
  destination: string;
  account_name: string;
  amount: number;
  status: string;
  created_at: string;
};

export type AdminReport = {
  id: string;
  user_email: string;
  username: string;
  subject: string;
  message: string;
  status: string;
  admin_reply: string | null;
  replied_at: string | null;
  created_at: string;
};

export type AdminErrorLog = {
  id: number;
  message: string;
  stack: string | null;
  context: unknown;
  ai_suggestion: string | null;
  fixed: boolean;
  created_at: string;
};

export type AdminReferral = {
  referred_email: string;
  referred_username: string;
  referrer_username: string;
  referrer_email: string | null;
  valid: boolean;
  created_at: string;
};

export type AdminRow = { uid: string; email: string | null; role: string; is_active: boolean; created_at: string };

/** RPC admin. Setiap fungsi memeriksa require_admin di server. */
export const adminApi = {
  setStatus: (ids: string[], status: string, reason?: string) =>
    rpc<number>('set_submissions_status', { p_ids: ids, p_status: status, p_reason: reason ?? null }),
  accept: (ids: string[]) => rpc<{ completed: number; failed: number }>('acc_submissions', { p_ids: ids }),
  reject: (ids: string[], reason: string) => rpc<{ completed: number; failed: number }>('reject_submissions', { p_ids: ids, p_reason: reason }),
  removeSubmissions: (ids: string[]) => rpc<number>('delete_submissions', { p_ids: ids }),
  approveWithdrawal: (id: string) => rpc<void>('approve_withdrawal', { p_id: id }),
  rejectWithdrawal: (id: string) => rpc<void>('reject_withdrawal', { p_id: id }),
  saveSettings: (patch: Record<string, unknown>) => rpc<Record<string, unknown>>('save_settings', { p_patch: patch }),
  saveRooms: (labels: Record<string, boolean>) => rpc<Record<string, boolean>>('save_storage_passwords', { p_labels: labels }),
  adjustBalance: (userId: string, amount: number, note: string) =>
    rpc<{ balance?: number }>('cg_admin_adjust_balance', { p_user_id: userId, p_amount: amount, p_note: note }),
  updateUser: (email: string, blocked: boolean, notes: string) =>
    rpc<void>('admin_update_user', { p_email: email, p_blocked: blocked, p_notes: notes }),
  setBlocked: (email: string, blocked: boolean) => rpc<void>('admin_set_blocked', { p_email: email, p_blocked: blocked }),
  deleteUser: (email: string) => rpc<void>('admin_delete_user', { p_email: email }),
  updateUserProfile: (email: string, username: string, dana: string) =>
    rpc<void>('admin_update_user_profile', { p_email: email, p_username: username, p_dana: dana }),
  unbanDevice: (fp: string) => rpc<boolean>('unban_device', { p_fp: fp }),
  banDevice: (fp: string, ua: string, label: string, reason: string, email: string | null) =>
    rpc<boolean>('ban_device', { p_fp: fp, p_ua: ua, p_label: label, p_reason: reason, p_email: email }),
  syncReferral: () => rpc<number>('sync_referral_validity'),
  payReferral: (email: string) => rpc<number>('pay_referral_bonus', { p_email: email }),
  replyReport: (id: string, text: string, dateLabel: string) =>
    rpc<void>('reply_report', { p_id: id, p_text: text, p_date_label: dateLabel }),
  sendNotification: (title: string, body: string) => rpc<number>('cg_admin_send_notification', { p_title: title, p_body: body }),
  listErrors: (limit = 30) => rpc<AdminErrorLog[]>('cg_admin_list_errors', { p_limit: limit }),
  saveErrorSuggestion: (id: number, suggestion: string) =>
    rpc<boolean>('cg_admin_save_error_suggestion', { p_id: id, p_suggestion: suggestion }),
  stockStats: () => rpc<Record<string, number>>('cg_admin_stock_stats'),
  stockAdd: (emails: string[]) => rpc<{ added?: number; skipped?: number }>('cg_admin_stock_add', { p_emails: emails }),
  stockRemove: (emails: string[]) => rpc<number>('cg_admin_stock_remove', { p_emails: emails }),
  stockReset: () => rpc<Record<string, unknown>>('cg_admin_stock_reset', { p_confirm: 'RESET' }),
  stockReleaseExpired: () => rpc<number>('cg_admin_stock_release_expired'),
  addAdmin: (uid: string, email: string) => rpc<void>('admin_add', { p_uid: uid, p_email: email }),
  setAdminActive: (uid: string, active: boolean) => rpc<void>('admin_set_active', { p_uid: uid, p_active: active }),
  removeAdmins: (uids: string[]) => rpc<number>('admin_remove', { p_uids: uids }),
  logActivity: (type: string, detail: string) => rpc<void>('log_admin_activity', { p_type: type, p_detail: detail }),
  withdrawalQueue: () => rpc<AdminWithdrawal[]>('get_withdrawal_queue'),
  siteStatus: () => rpc<{ maintenanceMode: boolean; maintenanceMessage: string; webName: string }>('public_site_status'),
};
