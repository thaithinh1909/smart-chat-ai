// File này quản lý toàn bộ các kết nối và sự kiện Realtime (Socket.IO) của hệ thống
// Bao gồm: Online/Offline, Phòng chat, Tin nhắn và WebRTC Call Signaling (Thoại / Video 1-1)

const db = require('../config/db');

// Map lưu trữ danh sách người dùng đang Online: { userId: socketId }
const onlineUsers = new Map();

// Map theo dõi cuộc gọi đang diễn ra / đang đổ chuông:
// { userId: { callId, peerId, conversationId, callType, state: 'ringing' | 'in_call' } }
const activeCalls = new Map();

// Map lưu timer tự hủy khi không bắt máy sau 30 giây: { callId: Timeout }
const callTimeouts = new Map();

const RING_TIMEOUT_MS = 30000;

// Hàm dọn dẹp trạng thái cuộc gọi và timer cho cả hai phía
const cleanupCall = (userId) => {
    const uid = Number(userId);
    const call = activeCalls.get(uid);
    if (!call) return null;

    if (callTimeouts.has(call.callId)) {
        clearTimeout(callTimeouts.get(call.callId));
        callTimeouts.delete(call.callId);
    }

    activeCalls.delete(uid);
    const peerCall = activeCalls.get(call.peerId);
    if (peerCall && peerCall.callId === call.callId) {
        activeCalls.delete(call.peerId);
    }

    return call;
};

const setupChatSocket = (io) => {
    io.on('connection', (socket) => {
        console.log(`⚡ Thiết bị mới kết nối Socket: ${socket.id}`);

        // ==========================================
        // [Phần A] Quản lý trạng thái Online & Kênh thông báo cá nhân
        // ==========================================
        socket.on('user_online', (userId) => {
            if (userId) {
                const uid = Number(userId);
                socket.userId = uid;
                onlineUsers.set(uid, socket.id);

                // Đưa người dùng vào "Kênh cá nhân" để nhận thông báo & cuộc gọi ở bất kỳ màn hình nào
                const personalRoom = `user_${uid}`;
                socket.join(personalRoom);

                console.log(`🟢 User ID ${uid} đang Online (Kênh cá nhân: ${personalRoom})`);
                io.emit('online_users', Array.from(onlineUsers.keys()));
            }
        });

        // ==========================================
        // [Phần B] Vào và Rời phòng chat (Room)
        // ==========================================
        socket.on('join_conversation', (conversationId) => {
            const roomName = `conversation_${conversationId}`;
            socket.join(roomName);
            console.log(`📥 Socket ${socket.id} đã vào phòng: ${roomName}`);
        });

        socket.on('leave_conversation', (conversationId) => {
            const roomName = `conversation_${conversationId}`;
            socket.leave(roomName);
            console.log(`📤 Socket ${socket.id} đã rời phòng: ${roomName}`);
        });

        // ==========================================
        // [Phần C] Nhận tin nhắn qua Socket, lưu MySQL và phát lại cho phòng chat
        // ==========================================
        socket.on('send_message', async (data) => {
            try {
                const { conversationId, senderId, content } = data;
                if (!conversationId || !senderId || !content) return;

                const [result] = await db.query(
                    `INSERT INTO messages (conversation_id, sender_id, content, type) VALUES (?, ?, ?, 'text')`,
                    [conversationId, senderId, content]
                );

                const newMessage = {
                    id: result.insertId,
                    conversation_id: Number(conversationId),
                    sender_id: Number(senderId),
                    content: content,
                    type: 'text',
                    created_at: new Date()
                };

                const roomName = `conversation_${conversationId}`;
                io.to(roomName).emit('receive_message', newMessage);
            } catch (error) {
                console.error('❌ Lỗi Socket send_message:', error);
                socket.emit('message_error', { message: 'Không thể gửi tin nhắn' });
            }
        });

        // ==========================================
        // [Phần D] WebRTC Call Signaling (Gọi thoại & Gọi video 1-1)
        // ==========================================

        // 1. Người gọi bắt đầu cuộc gọi
        socket.on('call_user', (data = {}) => {
            const callerId = Number(socket.userId || data.callerId);
            const calleeId = Number(data.calleeId);
            const callerName = data.callerName || 'Người dùng';
            const conversationId = data.conversationId ? Number(data.conversationId) : null;
            const callType = data.callType === 'video' ? 'video' : 'audio';

            if (!callerId || !calleeId || callerId === calleeId) {
                socket.emit('call_unavailable', {
                    calleeId,
                    reason: 'Thông tin cuộc gọi không hợp lệ.'
                });
                return;
            }

            // Kiểm tra người nhận có đang online không
            if (!onlineUsers.has(calleeId)) {
                socket.emit('call_unavailable', {
                    calleeId,
                    reason: 'Người dùng hiện đang ngoại tuyến.'
                });
                return;
            }

            // Kiểm tra máy bận (1 trong 2 người đang có cuộc gọi khác)
            if (activeCalls.has(callerId) || activeCalls.has(calleeId)) {
                socket.emit('call_busy', {
                    calleeId,
                    reason: 'Người dùng đang có cuộc gọi khác.'
                });
                return;
            }

            const callId = `${callerId}_${calleeId}_${Date.now()}`;

            activeCalls.set(callerId, {
                callId,
                peerId: calleeId,
                conversationId,
                callType,
                state: 'ringing'
            });

            activeCalls.set(calleeId, {
                callId,
                peerId: callerId,
                conversationId,
                callType,
                state: 'ringing'
            });

            // Hẹn giờ 30 giây nếu không bắt máy -> tự hủy cuộc gọi
            const timer = setTimeout(() => {
                const currentCall = activeCalls.get(callerId);
                if (currentCall && currentCall.callId === callId && currentCall.state === 'ringing') {
                    cleanupCall(callerId);
                    io.to(`user_${callerId}`).emit('call_no_answer', {
                        callId,
                        calleeId,
                        reason: 'Không có người bắt máy.'
                    });
                    io.to(`user_${calleeId}`).emit('call_cancelled', {
                        callId,
                        callerId,
                        reason: 'Cuộc gọi nhỡ (hết thời gian đổ chuông).'
                    });
                    console.log(`⏱️ Hết giờ đổ chuông cuộc gọi ${callId}`);
                }
            }, RING_TIMEOUT_MS);

            callTimeouts.set(callId, timer);

            // Báo ngược cho người gọi biết đang đổ chuông kèm callId
            socket.emit('call_ringing', {
                callId,
                calleeId,
                conversationId,
                callType
            });

            // Đẩy sự kiện cuộc gọi đến cho người nhận qua phòng cá nhân
            io.to(`user_${calleeId}`).emit('incoming_call', {
                callId,
                callerId,
                callerName,
                conversationId,
                callType
            });

            console.log(`📞 [${callType.toUpperCase()}] User ${callerId} đang gọi User ${calleeId} (${callId})`);
        });

        // 2. Người nhận bấm Nghe máy
        socket.on('accept_call', (data = {}) => {
            const calleeId = Number(socket.userId || data.calleeId);
            const call = activeCalls.get(calleeId);

            if (!call || (data.callId && call.callId !== data.callId)) {
                socket.emit('call_ended', {
                    callId: data.callId,
                    reason: 'Cuộc gọi không còn tồn tại.'
                });
                return;
            }

            if (callTimeouts.has(call.callId)) {
                clearTimeout(callTimeouts.get(call.callId));
                callTimeouts.delete(call.callId);
            }

            call.state = 'in_call';
            const callerCall = activeCalls.get(call.peerId);
            if (callerCall) callerCall.state = 'in_call';

            io.to(`user_${call.peerId}`).emit('call_accepted', {
                callId: call.callId,
                calleeId
            });

            console.log(`✅ User ${calleeId} đã nghe máy cuộc gọi ${call.callId}`);
        });

        // 3. Người nhận bấm Từ chối
        socket.on('reject_call', (data = {}) => {
            const calleeId = Number(socket.userId || data.calleeId);
            const call = cleanupCall(calleeId);
            if (!call) return;

            io.to(`user_${call.peerId}`).emit('call_rejected', {
                callId: call.callId,
                calleeId,
                reason: data.reason || 'Người nhận đã từ chối cuộc gọi.'
            });

            console.log(`🚫 User ${calleeId} đã từ chối cuộc gọi ${call.callId}`);
        });

        // 4. Người gọi bấm Hủy trước khi đối phương nghe
        socket.on('cancel_call', (data = {}) => {
            const callerId = Number(socket.userId || data.callerId);
            const call = cleanupCall(callerId);
            if (!call) return;

            io.to(`user_${call.peerId}`).emit('call_cancelled', {
                callId: call.callId,
                callerId,
                reason: data.reason || 'Người gọi đã hủy cuộc gọi.'
            });

            console.log(`❌ User ${callerId} đã hủy cuộc gọi ${call.callId}`);
        });

        // 5. Một trong hai bên bấm Kết thúc cuộc gọi
        socket.on('end_call', (data = {}) => {
            const uid = Number(socket.userId || data.userId);
            const call = cleanupCall(uid);
            if (!call) return;

            io.to(`user_${call.peerId}`).emit('call_ended', {
                callId: call.callId,
                endedBy: uid,
                reason: data.reason || 'Cuộc gọi đã kết thúc.'
            });

            console.log(`📴 Kết thúc cuộc gọi ${call.callId} (bởi User ${uid})`);
        });

        // 6. Chuyển tiếp tín hiệu WebRTC (SDP Offer, SDP Answer, ICE Candidate)
        socket.on('webrtc_offer', (data = {}) => {
            const targetUserId = Number(data.targetUserId);
            const fromUserId = Number(socket.userId || data.fromUserId);
            if (!targetUserId || !data.sdp) return;

            io.to(`user_${targetUserId}`).emit('webrtc_offer', {
                callId: data.callId,
                fromUserId,
                sdp: data.sdp
            });
        });

        socket.on('webrtc_answer', (data = {}) => {
            const targetUserId = Number(data.targetUserId);
            const fromUserId = Number(socket.userId || data.fromUserId);
            if (!targetUserId || !data.sdp) return;

            io.to(`user_${targetUserId}`).emit('webrtc_answer', {
                callId: data.callId,
                fromUserId,
                sdp: data.sdp
            });
        });

        socket.on('webrtc_ice_candidate', (data = {}) => {
            const targetUserId = Number(data.targetUserId);
            const fromUserId = Number(socket.userId || data.fromUserId);
            if (!targetUserId || !data.candidate) return;

            io.to(`user_${targetUserId}`).emit('webrtc_ice_candidate', {
                callId: data.callId,
                fromUserId,
                candidate: data.candidate
            });
        });

        // ==========================================
        // [Phần E] Xử lý khi người dùng tắt app hoặc mất mạng
        // ==========================================
        socket.on('disconnect', () => {
            if (socket.userId) {
                const uid = Number(socket.userId);

                // Chỉ xóa khỏi onlineUsers nếu đúng socket hiện tại bị ngắt
                if (onlineUsers.get(uid) === socket.id) {
                    onlineUsers.delete(uid);
                    console.log(`🔴 User ID ${uid} đã Offline.`);
                    io.emit('online_users', Array.from(onlineUsers.keys()));

                    // Nếu đang đổ chuông hoặc đang gọi mà rớt mạng -> báo kết thúc cho đối phương
                    const activeCall = cleanupCall(uid);
                    if (activeCall) {
                        const eventName = activeCall.state === 'ringing' ? 'call_ended' : 'call_ended';
                        io.to(`user_${activeCall.peerId}`).emit(eventName, {
                            callId: activeCall.callId,
                            endedBy: uid,
                            reason: 'Đối phương bị mất kết nối mạng.'
                        });
                        console.log(`⚠️ Hủy cuộc gọi ${activeCall.callId} do User ${uid} mất mạng.`);
                    }
                }
            } else {
                console.log(`🔌 Thiết bị ngắt kết nối Socket: ${socket.id}`);
            }
        });
    });
};

module.exports = { setupChatSocket, onlineUsers };