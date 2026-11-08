// File này xử lý logic liên quan đến Cuộc trò chuyện (Conversation) và Tin nhắn (Message)

const db = require('../config/db');

// ==========================================
// [A] LẤY HOẶC TẠO CUỘC TRÒ CHUYỆN 1-1
// ==========================================
const getOrCreateConversation = async (req, res) => {
    try {
        const currentUserId = req.user.userId; // Lấy từ Token
        const { receiverId } = req.body;       // Lấy từ request Flutter gửi lên

        if (!receiverId) {
            return res.status(400).json({ message: 'Thiếu receiverId' });
        }

        // 1. TÌM XEM 2 NGƯỜI ĐÃ CÓ PHÒNG CHAT PRIVATE CHƯA?
        // Logic SQL: Tìm conversation(type='private') mà cả currentUserId và receiverId đều là thành viên.
        const findChatQuery = `
            SELECT c.id 
            FROM conversations c
            JOIN conversation_members cm1 ON c.id = cm1.conversation_id
            JOIN conversation_members cm2 ON c.id = cm2.conversation_id
            WHERE c.type = 'private' 
              AND cm1.user_id = ? 
              AND cm2.user_id = ?
        `;
        const [existingChats] = await db.query(findChatQuery, [currentUserId, receiverId]);

        // Nếu đã từng chat, trả về ID phòng chat cũ
        if (existingChats.length > 0) {
            return res.status(200).json({ 
                message: 'Đã tìm thấy phòng chat cũ', 
                conversationId: existingChats[0].id 
            });
        }

        // 2. NẾU CHƯA TỪNG CHAT -> TẠO PHÒNG MỚI
        // Bỏ vào một Transaction (Giao dịch) để đảm bảo nếu lỗi thì rollback hết, không bị rác DB
        const connection = await db.getConnection();
        await connection.beginTransaction();

        try {
            // Bước 2.1: Tạo 1 record trong bảng conversations
            const [newConv] = await connection.query(
                `INSERT INTO conversations (type) VALUES ('private')`
            );
            const newConversationId = newConv.insertId;

            // Bước 2.2: Thêm 2 người vào bảng conversation_members
            await connection.query(
                `INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?), (?, ?)`,
                [newConversationId, currentUserId, newConversationId, receiverId]
            );

            await connection.commit(); // Xác nhận lưu thành công
            connection.release();      // Trả connection lại cho pool

            return res.status(201).json({ 
                message: 'Đã tạo phòng chat mới', 
                conversationId: newConversationId 
            });

        } catch (err) {
            await connection.rollback(); // Bị lỗi ở đâu đó thì quay xe
            connection.release();
            throw err;
        }

    } catch (error) {
        console.error('Lỗi getOrCreateConversation:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [B] GỬI TIN NHẮN (Lưu vào MySQL)
// ==========================================
const sendMessage = async (req, res) => {
    try {
        const senderId = req.user.userId;
        const { conversationId, content } = req.body;

        if (!conversationId || !content) {
            return res.status(400).json({ message: 'Thiếu conversationId hoặc content' });
        }

        // Insert vào bảng messages
        const [result] = await db.query(
            `INSERT INTO messages (conversation_id, sender_id, content, type) VALUES (?, ?, ?, 'text')`,
            [conversationId, senderId, content]
        );

        // Trả về tin nhắn vừa tạo để hiển thị luôn
        res.status(201).json({
            id: result.insertId,
            conversation_id: conversationId,
            sender_id: senderId,
            content: content,
            type: 'text',
            created_at: new Date()
        });

    } catch (error) {
        console.error('Lỗi sendMessage:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

// ==========================================
// [C] LẤY LỊCH SỬ TIN NHẮN CỦA 1 PHÒNG
// ==========================================
const getMessages = async (req, res) => {
    try {
        // Lấy ID phòng chat từ URL (vd: /api/chat/1/messages -> params là 1)
        const { conversationId } = req.params; 

        // Query lấy tin nhắn, sắp xếp theo thời gian cũ -> mới (ASC)
        const [messages] = await db.query(
            `SELECT id, sender_id, content, type, created_at 
             FROM messages 
             WHERE conversation_id = ? 
             ORDER BY created_at ASC`,
            [conversationId]
        );

        res.status(200).json(messages);

    } catch (error) {
        console.error('Lỗi getMessages:', error);
        res.status(500).json({ message: 'Lỗi Server' });
    }
};

module.exports = { getOrCreateConversation, sendMessage, getMessages };