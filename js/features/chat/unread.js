// unread.js | 채팅방의 "안 읽은 새 메시지" 숫자
//   어디까지 읽었는지는 이 기기(localStorage)에만 기억합니다. 서버에는 저장하지 않습니다.
//   메시지 조회는 서버 규칙(RLS)을 그대로 따르므로 차단한 사람의 글은 세지 않습니다.
import { sb } from '../../core/supabase.js';
import { on, emit, userId, hasSession } from '../../core/store.js';

export const chatUnread = { total: 0, rooms: {} };
let channel = null;
let channelUser = null;
let openRoom = null;

const key = () => `kl_chat_read_${userId()}`;
function load() {
  try { return JSON.parse(localStorage.getItem(key())); } catch { return null; }
}
function save(seen) {
  try { localStorage.setItem(key(), JSON.stringify(seen)); } catch { /* 저장소를 못 쓰면 숫자만 안 남음 */ }
}

function publish(rooms) {
  chatUnread.rooms = rooms;
  chatUnread.total = Object.values(rooms).reduce((a, b) => a + b, 0);
  emit('chatUnread');
}

export async function refreshChatUnread() {
  if (!hasSession()) return publish({});
  const me = userId();
  let seen = load();
  if (!seen) {                                      // 처음이면 지금까지의 글은 읽은 것으로 시작
    const { data, error } = await sb.from('chat_messages').select('id').order('id', { ascending: false }).limit(1);
    if (error || me !== userId()) return;
    save({ base: data[0]?.id ?? 0, rooms: {} });
    return publish({});
  }
  const { data, error } = await sb.from('chat_messages').select('id,room_id')
    .gt('id', seen.base).neq('author_id', me).order('id', { ascending: false }).limit(100);
  if (error || me !== userId()) return;
  seen = load() ?? seen;                            // 기다리는 동안 읽었을 수 있음
  const rooms = {};
  for (const m of data) {
    if (m.room_id !== openRoom && m.id > (seen.rooms[m.room_id] ?? seen.base)) rooms[m.room_id] = (rooms[m.room_id] ?? 0) + 1;
  }
  publish(rooms);
}

// 채팅방 화면에서 메시지를 보여 줄 때마다 부릅니다
export function markRoomRead(roomId, lastId) {
  if (!hasSession()) return;
  const seen = load() ?? { base: 0, rooms: {} };
  if (lastId > (seen.rooms[roomId] ?? seen.base)) { seen.rooms[roomId] = lastId; save(seen); }
  if (chatUnread.rooms[roomId]) { const rooms = { ...chatUnread.rooms }; delete rooms[roomId]; publish(rooms); }
}
export function setOpenRoom(roomId) { openRoom = roomId; }

function stop() {
  if (channel) { sb.removeChannel(channel); channel = null; }
  channelUser = null;
}

function sync() {
  const uid = hasSession() ? userId() : null;
  if (!uid) { stop(); publish({}); return; }
  if (channelUser === uid) return;
  stop();
  channelUser = uid;
  channel = sb.channel(`chat-unread-${uid}`)
    .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'chat_messages' }, () => { refreshChatUnread(); })
    .subscribe();
  refreshChatUnread();
}

export function startChatUnread() {
  on('auth', sync);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'visible') refreshChatUnread(); });
  sync();
}
