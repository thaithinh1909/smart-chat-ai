// File này quản lý toàn bộ các kết nối và sự kiện Realtime (Socket.IO) của hệ thống.

const db = require('../config/db');

// Map lưu trữ danh sách người dùng đang Online: { userId: socketId }
const onlineUsers = new Map();

const setupChatSocket = (io) => {
    io.on('connection', (socket) => {
        console.log(`⚡ Thiết bị mới kết nối Socket: ${socket.id}`);

        // ==========================================
        // [Phần A] Quản lý trạng thái Online & Kênh thông báo cá nhân
        // ==========================================
        socket.on('user_online', (userId) => {
            if (userId) {
                socket.userId = Number(userId);
                onlineUsers.set(Number(userId), socket.id);

                // Đưa người dùng vào "Kênh cá nhân" để nhận thông báo dù đang ở bất kỳ màn hình nào
                const personalRoom = `user_${userId}`;
                socket.join(personalRoom);

                console.log(`🟢 User ID ${userId} đang Online (Kênh thông báo: ${personalRoom})`);

                // Báo cho tất cả mọi người danh sách các userId đang online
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
        // [Phần D] Xử lý khi người dùng tắt app hoặc mất mạng
        // ==========================================
        socket.on('disconnect', () => {
            if (socket.userId) {
                onlineUsers.delete(Number(socket.userId));
                console.log(`🔴 User ID ${socket.userId} đã Offline.`);
                io.emit('online_users', Array.from(onlineUsers.keys()));
            } else {
                console.log(`🔌 Thiết bị ngắt kết nối Socket: ${socket.id}`);
            }
        });
    });
};

module.exports = { setupChatSocket, onlineUsers };