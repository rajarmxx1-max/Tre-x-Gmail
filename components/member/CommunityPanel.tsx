'use client';

import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import { Loader2, Send, MessageCircle } from 'lucide-react';
import { supabase } from '@/lib/supabase';
import { useToast } from '@/components/ui/Toast';

interface CommunityMessage {
  id: string;
  user_id: string;
  user_email: string;
  message: string;
  created_at: string;
  relative_time: string;
}

export function CommunityPanel() {
  const toast = useToast();
  const [messages, setMessages] = useState<CommunityMessage[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [newMessage, setNewMessage] = useState('');
  const [sending, setSending] = useState(false);

  useEffect(() => {
    fetchMessages();

    // Real-time subscription
    const channel = supabase
      .channel('community_messages')
      .on(
        'postgres_changes',
        { event: '*', schema: 'public', table: 'community_messages' },
        () => {
          fetchMessages();
        }
      )
      .subscribe();

    // Auto-refresh every 30 seconds
    const interval = setInterval(fetchMessages, 30000);

    return () => {
      clearInterval(interval);
      channel.unsubscribe();
    };
  }, []);

  const fetchMessages = async () => {
    try {
      setLoading(true);
      const { data, error: err } = await supabase.rpc('cg_community_messages_v2', {
        p_limit: 100,
        p_offset: 0,
      });

      if (err) throw err;

      setMessages(data || []);
      setError(null);
    } catch (err) {
      console.error('Error fetching messages:', err);
      setError('Gagal memuat pesan komunitas');
    } finally {
      setLoading(false);
    }
  };

  const handleSend = async () => {
    if (!newMessage.trim()) return;

    try {
      setSending(true);
      const { error: err } = await supabase.rpc('submit_community_message', {
        p_message: newMessage,
      });

      if (err) throw err;

      setNewMessage('');
      toast('Pesan terkirim!', 'ok');
      await fetchMessages();
    } catch (err: any) {
      console.error('Error sending message:', err);
      toast(err.message || 'Gagal mengirim pesan', 'error');
    } finally {
      setSending(false);
    }
  };

  if (loading) {
    return (
      <div className="flex justify-center py-12">
        <Loader2 className="h-6 w-6 animate-spin text-trex-forest" />
      </div>
    );
  }

  if (error) {
    return (
      <div className="rounded-lg border border-line/20 bg-surface p-6 text-center">
        <p className="text-sm text-ink-soft">{error}</p>
      </div>
    );
  }

  return (
    <motion.div
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      className="space-y-6"
    >
      {/* Input Area */}
      <div className="rounded-lg border border-line/20 bg-surface p-6">
        <label className="text-sm font-medium text-ink-soft">Tulis Pesan</label>
        <div className="mt-3 flex gap-3">
          <textarea
            value={newMessage}
            onChange={(e) => setNewMessage(e.target.value)}
            disabled={sending}
            placeholder="Bagikan pemikiran atau tanyakan sesuatu..."
            rows={3}
            maxLength={500}
            className="flex-grow rounded-lg border border-line/20 bg-bg px-3 py-2 text-sm text-ink placeholder:text-ink-soft/70 focus:border-trex-forest focus:ring-2 focus:ring-trex-forest/30 focus:outline-none disabled:opacity-50"
          />
        </div>
        <div className="mt-2 flex items-center justify-between">
          <p className="text-xs text-ink-soft">{newMessage.length}/500 karakter</p>
          <button
            onClick={handleSend}
            disabled={sending || !newMessage.trim()}
            className="flex items-center gap-2 rounded-lg bg-trex-forest px-4 py-2 text-sm font-medium text-white hover:bg-trex-deep disabled:opacity-50"
          >
            <Send className="h-4 w-4" />
            {sending ? 'Mengirim...' : 'Kirim'}
          </button>
        </div>
      </div>

      {/* Messages */}
      <div className="space-y-3">
        {messages.length === 0 ? (
          <div className="rounded-lg border border-line/20 bg-surface p-12 text-center">
            <MessageCircle className="h-12 w-12 text-ink-soft mx-auto mb-4" />
            <p className="text-sm text-ink-soft">Belum ada pesan komunitas</p>
            <p className="text-xs text-ink-soft mt-2">Jadilah yang pertama berbagi pesan!</p>
          </div>
        ) : (
          messages.map((msg, idx) => (
            <motion.div
              key={msg.id}
              initial={{ opacity: 0, x: -20 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ delay: idx * 0.05 }}
              className="rounded-lg border border-line/20 bg-surface p-4 hover:bg-surface/80 transition-colors"
            >
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0 flex-grow">
                  <p className="text-sm font-medium text-trex-forest break-all">
                    {msg.user_email.split('@')[0]}
                  </p>
                  <p className="mt-2 text-sm text-ink break-words">{msg.message}</p>
                </div>
                <p className="flex-shrink-0 text-xs text-ink-soft whitespace-nowrap">
                  {msg.relative_time}
                </p>
              </div>
            </motion.div>
          ))
        )}
      </div>
    </motion.div>
  );
}
