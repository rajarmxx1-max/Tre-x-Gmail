import { rpc } from './rpc';

export type SubmitSummary = { total: number; success: number; disable: number; duplicate?: number; unregistered: number };
export type NotificationRow = { id: number; title: string; body: string; created_at: string; is_read: boolean };

export type LeaderRow = { user_id: string; username: string; photo: string; total_accepted: number };
export type Report = {
  id: string;
  subject: string;
  message: string;
  status: string;
  admin_reply: string | null;
  replied_at: string | null;
  created_at: string;
};

/** RPC yang dipakai dashboard member. Semua penulisan lewat sini. */
export const memberApi = {
  checkGmailDuplicates: (emails: string[]) => rpc<{ duplicates: string[] }>('check_gmail_duplicates', { p_emails: emails }),
  submitEmails: (type: 'gmail' | 'captcha', password: string, emails: string[], dateLabel: string, room = '') =>
    rpc<SubmitSummary>('submit_emails', {
      p_type: type,
      p_password: password,
      p_emails: emails,
      p_date_label: dateLabel,
      p_offset: 0,
      p_room: room,
    }),
  gmailTotal: () => rpc<number>('gmail_total'),
  gmailTargetReached: () => rpc<boolean>('gmail_target_reached'),
  featureMaintOn: (key: string) => rpc<boolean>('feature_maint_on', { p_key: key }),
  featureMaintMessage: (key: string) => rpc<string>('feature_maint_message', { p_key: key }),
  requestWithdrawal: (input: { method: string; destination: string; amount: number; dateLabel: string; accountName: string }) =>
    rpc<string>('request_withdrawal', {
      p_method: input.method,
      p_destination: input.destination,
      p_amount: input.amount,
      p_date_label: input.dateLabel,
      p_account_name: input.accountName,
    }),
  myNotifications: (limit = 30) => rpc<NotificationRow[]>('cg_my_notifications_v2', { p_limit: limit }),
  markNotificationRead: (id: number) => rpc<boolean>('cg_mark_notification_read', { p_id: id }),
  setMyPhoto: (photo: string) => rpc<void>('set_my_photo', { p_photo: photo }),
  updateMyProfile: (username: string, dana: string) =>
    rpc<void>('update_my_profile', { p_username: username, p_dana: dana }),

  // Generate stok Gmail terdaftar.
  stockClaim: (qty: number) => rpc<string[]>('cg_stock_claim', { p_qty: qty }),
  myStock: () => rpc<{ email: string; status: string; checkStatus: string | null }[]>('cg_my_stock'),
  stockRelease: (email: string) => rpc<boolean>('cg_stock_release', { p_email: email }),
  stockReleaseOwn: () => rpc<number>('cg_stock_release_own'),

  leaderboard: (limit: number) => rpc<LeaderRow[]>('get_leaderboard', { p_limit: limit }),

  submitReport: (subject: string, message: string, dateLabel: string) =>
    rpc<string>('submit_report', { p_subject: subject, p_message: message, p_date_label: dateLabel }),
};
