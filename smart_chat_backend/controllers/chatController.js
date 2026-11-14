// File này xử lý toàn bộ logic: Chat 1-1, Group Chat, Upload Ảnh,
// Tìm kiếm tin nhắn, Xóa tin nhắn, Yêu thích và Thống kê.

const db = require('../config/db');

// Tự động đảm bảo cột is_favorite tồn tại trong bảng conversation_members
(async () => {
    try {
        await db.query(`
            ALTER TABLE conversation_members 
            ADD COLUMN IF NOT EXISTS is_favorite TINYINT(1) NOT NULL DEFAULT 0
        `);
    } catch (_) {
        // Bỏ qua nếu cột đã tồn tại
    }
})();

// ==========================================
// [A] LẤY HOẶC TẠO CUỘC TRÒ CHUYỆN 1-1
// ==========================================
const getOrCreateConversation = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const { receiverId } = req.body;

        if (!receiverId) {
            return res.status(400).json({ message: 'Thiếu receiverId' });
        }

        const findChatQuery = `
            SELECT c.id, cm1.is_favorite
            FROM conversations c
            JOIN conversation_members cm1 ON c.id = cm1.conversation_id
            JOIN conversation_members cm2 ON c.id = cm2.conversation_id
            WHERE c.type = 'private' 
              AND cm1.user_id = ? 
              AND cm2.user_id = ?
        `;
        const [existingChats] = await db.query(findChatQuery, [currentUserId, receiverId]);

        if (existingChats.length > 0) {
            return res.status(200).json({ 
                message: 'Đã tìm thấy phòng chat cũ', 
                conversationId: existingChats[0].id,
                isFavorite: Boolean(existingChats[0].is_favorite)
            });
        }

        const connection = await db.getConnection();
        await connection.beginTransaction();

        try {
            const [newConv] = await connection.query(
                `INSERT INTO conversations (type) VALUES ('private')`
            );
            const newConversationId = newConv.insertId;

            await connection.query(
                `INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?), (?, ?)`,
                [newConversationId, currentUserId, newConversationId, receiverId]
            );

            await connection.commit();
            connection.release();

            return res.status(201).json({ 
                message: 'Đã tạo phòng chat mới', 
                conversationId: newConversationId,
                isFavorite: false
            });

        } catch (err) {
            await connection.rollback();
            connection.release();
            throw err;
        }

    } catch (error) {
        console.error('Lỗi getOrCreateConversation:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [B] GỬI TIN NHẮN (Hỗ trợ cả 'text' và 'image')
// ==========================================
const sendMessage = async (req, res) => {
    try {
        const senderId = req.user.userId;
        const { conversationId, content, type } = req.body;

        if (!conversationId || !content) {
            return res.status(400).json({ message: 'Thiếu conversationId hoặc content' });
        }

        const messageType = type === 'image' ? 'image' : 'text';

        const [result] = await db.query(
            `INSERT INTO messages (conversation_id, sender_id, content, type) VALUES (?, ?, ?, ?)`,
            [conversationId, senderId, content, messageType]
        );

        const [users] = await db.query(
            `SELECT username FROM users WHERE id = ?`,
            [senderId]
        );
        const senderName = users.length > 0 ? users[0].username : 'Người dùng';

        const savedMessage = {
            id: result.insertId,
            conversation_id: Number(conversationId),
            sender_id: Number(senderId),
            sender_name: senderName,
            content: content,
            type: messageType,
            created_at: new Date()
        };

        const io = req.app.get('io');
        if (io) {
            const roomName = `conversation_${conversationId}`;
            io.to(roomName).emit('receive_message', savedMessage);

            const [members] = await db.query(
                `SELECT cm.user_id, c.type, c.name 
                 FROM conversation_members cm
                 JOIN conversations c ON cm.conversation_id = c.id
                 WHERE cm.conversation_id = ?`,
                [conversationId]
            );

            for (const member of members) {
                if (Number(member.user_id) !== Number(senderId)) {
                    const notificationPayload = {
                        id: savedMessage.id,
                        conversation_id: Number(conversationId),
                        conversation_type: member.type,
                        group_name: member.name,
                        sender_id: Number(senderId),
                        sender_name: senderName,
                        content: messageType === 'image' ? '📷 [Hình ảnh]' : content,
                        created_at: savedMessage.created_at
                    };

                    io.to(`user_${member.user_id}`).emit('new_notification', notificationPayload);
                }
            }
        }

        res.status(201).json(savedMessage);

    } catch (error) {
        console.error('Lỗi sendMessage:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [C] UPLOAD HÌNH ẢNH LÊN SERVER
// ==========================================
const uploadImage = async (req, res) => {
    try {
        if (!req.file) {
            return res.status(400).json({ message: 'Vui lòng chọn một file hình ảnh!' });
        }

        const imageUrl = `/uploads/${req.file.filename}`;

        res.status(201).json({
            message: 'Tải ảnh lên thành công!',
            imageUrl: imageUrl
        });
    } catch (error) {
        console.error('Lỗi uploadImage:', error);
        res.status(500).json({ message: 'Lỗi Server khi tải ảnh lên' });
    }
};

// ==========================================
// [D] LẤY LỊCH SỬ TIN NHẮN CỦA 1 PHÒNG
// ==========================================
const getMessages = async (req, res) => {
    try {
        const { conversationId } = req.params; 

        const [messages] = await db.query(
            `SELECT m.id, m.conversation_id, m.sender_id, u.username AS sender_name, m.content, m.type, m.created_at 
             FROM messages m
             JOIN users u ON m.sender_id = u.id
             WHERE m.conversation_id = ? 
             ORDER BY m.created_at ASC`,
            [conversationId]
        );

        res.status(200).json(messages);

    } catch (error) {
        console.error('Lỗi getMessages:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [E] TÌM KIẾM TIN NHẮN TRONG 1 PHÒNG CHAT
// ==========================================
const searchMessages = async (req, res) => {
    try {
        const { conversationId } = req.params;
        const keyword = req.query.keyword ? req.query.keyword.trim() : '';

        const [messages] = await db.query(
            `SELECT m.id, m.conversation_id, m.sender_id, u.username AS sender_name, m.content, m.type, m.created_at 
             FROM messages m
             JOIN users u ON m.sender_id = u.id
             WHERE m.conversation_id = ? 
               AND m.type = 'text' 
               AND m.content LIKE ?
             ORDER BY m.created_at ASC`,
            [conversationId, `%${keyword}%`]
        );

        res.status(200).json(messages);
    } catch (error) {
        console.error('Lỗi searchMessages:', error);
        res.status(500).json({ message: 'Lỗi Server khi tìm kiếm tin nhắn' });
    }
};

// ==========================================
// [F] XÓA TIN NHẮN (CHỈ NGƯỜI GỬI MỚI ĐƯỢC XÓA) + PHÁT SOCKET REALTIME
// ==========================================
const deleteMessage = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const { messageId } = req.params;

        // 1. Kiểm tra tin nhắn có tồn tại không và ai là người gửi
        const [rows] = await db.query(
            'SELECT id, conversation_id, sender_id FROM messages WHERE id = ?',
            [messageId]
        );

        if (rows.length === 0) {
            return res.status(404).json({ message: 'Tin nhắn không tồn tại!' });
        }

        const msg = rows[0];
        if (Number(msg.sender_id) !== Number(currentUserId)) {
            return res.status(403).json({ message: 'Bạn chỉ có thể xóa tin nhắn của chính mình!' });
        }

        // 2. Xóa khỏi MySQL
        await db.query('DELETE FROM messages WHERE id = ?', [messageId]);

        // 3. Phát sự kiện Socket.IO để mọi người trong phòng thấy tin nhắn biến mất ngay
        const io = req.app.get('io');
        if (io) {
            io.to(`conversation_${msg.conversation_id}`).emit('message_deleted', {
                messageId: Number(messageId),
                conversationId: Number(msg.conversation_id)
            });
        }

        res.status(200).json({
            message: 'Đã xóa tin nhắn thành công!',
            messageId: Number(messageId)
        });
    } catch (error) {
        console.error('Lỗi deleteMessage:', error);
        res.status(500).json({ message: 'Lỗi Server khi xóa tin nhắn' });
    }
};

// ==========================================
// [G] ĐÁNH DẤU / BỎ ĐÁNH DẤU CUỘC TRÒ CHUYỆN YÊU THÍCH (⭐)
// ==========================================
const toggleFavorite = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const { conversationId } = req.body;

        if (!conversationId) {
            return res.status(400).json({ message: 'Thiếu conversationId!' });
        }

        // Kiểm tra trạng thái yêu thích hiện tại
        const [rows] = await db.query(
            'SELECT is_favorite FROM conversation_members WHERE conversation_id = ? AND user_id = ?',
            [conversationId, currentUserId]
        );

        if (rows.length === 0) {
            return res.status(404).json({ message: 'Bạn không thuộc cuộc trò chuyện này!' });
        }

        const newStatus = rows[0].is_favorite ? 0 : 1;

        await db.query(
            'UPDATE conversation_members SET is_favorite = ? WHERE conversation_id = ? AND user_id = ?',
            [newStatus, conversationId, currentUserId]
        );

        res.status(200).json({
            message: newStatus ? 'Đã thêm vào Yêu thích ⭐' : 'Đã bỏ đánh dấu Yêu thích',
            conversationId: Number(conversationId),
            isFavorite: Boolean(newStatus)
        });
    } catch (error) {
        console.error('Lỗi toggleFavorite:', error);
        res.status(500).json({ message: 'Lỗi Server khi cập nhật Yêu thích' });
    }
};

// ==========================================
// [H] LẤY DANH SÁCH CÁC CUỘC TRÒ CHUYỆN YÊU THÍCH CỦA TÔI
// ==========================================
const getFavorites = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        const [rows] = await db.query(
            'SELECT conversation_id FROM conversation_members WHERE user_id = ? AND is_favorite = 1',
            [currentUserId]
        );

        const favoriteIds = rows.map((r) => Number(r.conversation_id));
        res.status(200).json(favoriteIds);
    } catch (error) {
        console.error('Lỗi getFavorites:', error);
        res.status(500).json({ message: 'Lỗi Server khi lấy danh sách Yêu thích' });
    }
};

// ==========================================
// [I] THỐNG KÊ HOẠT ĐỘNG NHẮN TIN (📊 STATISTICS)
// ==========================================
const getStatistics = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        // 1. Tổng số tin nhắn chính mình đã gửi
        const [[sentRow]] = await db.query(
            'SELECT COUNT(*) AS count FROM messages WHERE sender_id = ?',
            [currentUserId]
        );

        // 2. Tổng số tin nhắn trong các cuộc trò chuyện mà mình tham gia
        const [[totalMsgRow]] = await db.query(
            `SELECT COUNT(*) AS count 
             FROM messages m
             JOIN conversation_members cm ON m.conversation_id = cm.conversation_id
             WHERE cm.user_id = ?`,
            [currentUserId]
        );

        // 3. Số lượng cuộc trò chuyện 1-1 (private)
        const [[privateConvRow]] = await db.query(
            `SELECT COUNT(*) AS count 
             FROM conversations c
             JOIN conversation_members cm ON c.id = cm.conversation_id
             WHERE cm.user_id = ? AND c.type = 'private'`,
            [currentUserId]
        );

        // 4. Số lượng nhóm (group) đang tham gia
        const [[groupConvRow]] = await db.query(
            `SELECT COUNT(*) AS count 
             FROM conversations c
             JOIN conversation_members cm ON c.id = cm.conversation_id
             WHERE cm.user_id = ? AND c.type = 'group'`,
            [currentUserId]
        );

        // 5. Số lượng hình ảnh đã chia sẻ trong các phòng của mình
        const [[imageRow]] = await db.query(
            `SELECT COUNT(*) AS count 
             FROM messages m
             JOIN conversation_members cm ON m.conversation_id = cm.conversation_id
             WHERE cm.user_id = ? AND m.type = 'image'`,
            [currentUserId]
        );

        // 6. Số cuộc trò chuyện đánh dấu Yêu thích
        const [[favRow]] = await db.query(
            `SELECT COUNT(*) AS count 
             FROM conversation_members 
             WHERE user_id = ? AND is_favorite = 1`,
            [currentUserId]
        );

        res.status(200).json({
            my_sent_messages: Number(sentRow.count),
            total_messages: Number(totalMsgRow.count),
            private_conversations: Number(privateConvRow.count),
            group_conversations: Number(groupConvRow.count),
            total_conversations: Number(privateConvRow.count) + Number(groupConvRow.count),
            shared_images: Number(imageRow.count),
            favorite_conversations: Number(favRow.count)
        });
    } catch (error) {
        console.error('Lỗi getStatistics:', error);
        res.status(500).json({ message: 'Lỗi Server khi lấy thống kê' });
    }
};

// ==========================================
// [J] CÁC HÀM GROUP CHAT (GIỮ NGUYÊN)
// ==========================================
const createGroup = async (req, res) => {
    try {
        const creatorId = req.user.userId;
        const { name, memberIds } = req.body;

        if (!name || !name.trim()) {
            return res.status(400).json({ message: 'Vui lòng nhập tên nhóm!' });
        }

        const rawMembers = Array.isArray(memberIds) ? memberIds.map(Number) : [];
        const uniqueMemberIds = Array.from(new Set([Number(creatorId), ...rawMembers]));

        if (uniqueMemberIds.length < 2) {
            return res.status(400).json({ message: 'Nhóm cần có ít nhất 2 thành viên!' });
        }

        const connection = await db.getConnection();
        await connection.beginTransaction();

        try {
            const [newGroup] = await connection.query(
                `INSERT INTO conversations (type, name) VALUES ('group', ?)`,
                [name.trim()]
            );
            const conversationId = newGroup.insertId;

            for (const userId of uniqueMemberIds) {
                await connection.query(
                    `INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?)`,
                    [conversationId, userId]
                );
            }

            await connection.commit();
            connection.release();

            res.status(201).json({
                message: 'Tạo nhóm thành công!',
                group: {
                    id: conversationId,
                    name: name.trim(),
                    type: 'group',
                    member_count: uniqueMemberIds.length,
                    is_favorite: 0
                }
            });
        } catch (err) {
            await connection.rollback();
            connection.release();
            throw err;
        }
    } catch (error) {
        console.error('Lỗi createGroup:', error);
        res.status(500).json({ message: 'Lỗi Server khi tạo nhóm' });
    }
};

const getUserGroups = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        const query = `
            SELECT c.id, c.name, c.type, c.created_at, cm.is_favorite,
                   (SELECT COUNT(*) FROM conversation_members cm2 WHERE cm2.conversation_id = c.id) AS member_count
            FROM conversations c
            JOIN conversation_members cm ON c.id = cm.conversation_id
            WHERE cm.user_id = ? AND c.type = 'group'
            ORDER BY cm.is_favorite DESC, c.created_at DESC
        `;
        const [groups] = await db.query(query, [currentUserId]);

        res.status(200).json(groups);
    } catch (error) {
        console.error('Lỗi getUserGroups:', error);
        res.status(500).json({ message: 'Lỗi Server khi lấy danh sách nhóm' });
    }
};

const renameGroup = async (req, res) => {
    try {
        const { conversationId } = req.params;
        const { name } = req.body;

        if (!name || !name.trim()) {
            return res.status(400).json({ message: 'Tên nhóm không được để trống!' });
        }

        await db.query(
            `UPDATE conversations SET name = ? WHERE id = ? AND type = 'group'`,
            [name.trim(), conversationId]
        );

        res.status(200).json({
            message: 'Đổi tên nhóm thành công!',
            name: name.trim()
        });
    } catch (error) {
        console.error('Lỗi renameGroup:', error);
        res.status(500).json({ message: 'Lỗi Server khi đổi tên nhóm' });
    }
};

const getGroupMembers = async (req, res) => {
    try {
        const { conversationId } = req.params;

        const [members] = await db.query(
            `SELECT u.id, u.username, u.email, u.avatar_url, cm.joined_at
             FROM conversation_members cm
             JOIN users u ON cm.user_id = u.id
             WHERE cm.conversation_id = ?
             ORDER BY cm.joined_at ASC`,
            [conversationId]
        );

        res.status(200).json(members);
    } catch (error) {
        console.error('Lỗi getGroupMembers:', error);
        res.status(500).json({ message: 'Lỗi Server khi lấy thành viên nhóm' });
    }
};

const addGroupMember = async (req, res) => {
    try {
        const { conversationId } = req.params;
        const { userId } = req.body;

        if (!userId) {
            return res.status(400).json({ message: 'Thiếu userId cần thêm!' });
        }

        await db.query(
            `INSERT IGNORE INTO conversation_members (conversation_id, user_id) VALUES (?, ?)`,
            [conversationId, userId]
        );

        res.status(200).json({ message: 'Đã thêm thành viên vào nhóm!' });
    } catch (error) {
        console.error('Lỗi addGroupMember:', error);
        res.status(500).json({ message: 'Lỗi Server khi thêm thành viên' });
    }
};

const removeGroupMember = async (req, res) => {
    try {
        const { conversationId, userId } = req.params;

        await db.query(
            `DELETE FROM conversation_members WHERE conversation_id = ? AND user_id = ?`,
            [conversationId, userId]
        );

        res.status(200).json({ message: 'Đã xóa thành viên khỏi nhóm!' });
    } catch (error) {
        console.error('Lỗi removeGroupMember:', error);
        res.status(500).json({ message: 'Lỗi Server khi xóa thành viên' });
    }
};

module.exports = {
    getOrCreateConversation,
    sendMessage,
    uploadImage,
    getMessages,
    searchMessages,
    deleteMessage,
    toggleFavorite,
    getFavorites,
    getStatistics,
    createGroup,
    getUserGroups,
    renameGroup,
    getGroupMembers,
    addGroupMember,
    removeGroupMember
};