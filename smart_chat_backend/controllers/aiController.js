// File này nhận Request từ aiRoutes, kiểm tra quyền truy cập, đọc/ghi MySQL, phát Socket.IO và gọi aiService để xử lý AI.
// Dữ liệu đi: Client (kèm JWT) -> authMiddleware -> aiController -> MySQL -> aiService (Gemini) -> kiểm tra dữ liệu -> trả JSON.

const db = require('../config/db');
const { callGemini, listAvailableModels, AiServiceError } = require('../services/aiService');
const {
    buildHealthCheckPrompt,
    buildSmartRepliesPrompt,
    buildSummaryPrompt,
    buildTranslatePrompt,
    buildSmartBotSystemInstruction,
    buildExtractTasksPrompt
} = require('../utils/aiPrompts');

// Danh sách ngôn ngữ đích được hỗ trợ cho Tính năng 3 (Dịch tin nhắn)
const SUPPORTED_TRANSLATE_LANGS = {
    vi: 'Tiếng Việt',
    en: 'Tiếng Anh',
    ja: 'Tiếng Nhật',
    ko: 'Tiếng Hàn'
};

// Thông tin định danh tài khoản hệ thống Smart Bot AI (Tính năng 4)
const SMART_BOT_EMAIL = 'smartbot@ai.system';
const SMART_BOT_USERNAME = 'Smart Bot AI';

// ==========================================
// [Phần A] Các hàm dùng chung: Kiểm tra thành viên, Xử lý lỗi, Tìm Smart Bot, Kiểm tra JSON Task
// ==========================================
// Nếu xóa verifyConversationMember: Người lạ có thể đoán conversationId/messageId để đọc trộm tin nhắn phòng người khác.
const verifyConversationMember = async (conversationId, userId) => {
    const [rows] = await db.query(
        'SELECT conversation_id, last_read_message_id FROM conversation_members WHERE conversation_id = ? AND user_id = ?',
        [conversationId, userId]
    );
    return rows.length > 0 ? rows[0] : null;
};

const handleAiError = (res, error, contextName) => {
    if (error instanceof AiServiceError) {
        console.error(`⚠️ [${contextName}] ${error.debugDetail}`);
        return res.status(error.statusCode).json({
            success: false,
            message: error.userMessage
        });
    }

    console.error(`❌ [${contextName}] Lỗi không xác định:`, error);
    return res.status(500).json({
        success: false,
        message: 'AI đang bận, vui lòng thử lại sau.'
    });
};

const ensureSmartBotUser = async () => {
    const [existing] = await db.query(
        'SELECT id, username, email, avatar_url FROM users WHERE email = ? LIMIT 1',
        [SMART_BOT_EMAIL]
    );

    if (existing.length > 0) {
        return existing[0];
    }

    await db.query(
        `INSERT IGNORE INTO users (username, email, password_hash, avatar_url)
         VALUES (?, ?, ?, NULL)`,
        [SMART_BOT_USERNAME, SMART_BOT_EMAIL, 'SYSTEM_BOT_NO_PASSWORD_LOGIN']
    );

    const [created] = await db.query(
        'SELECT id, username, email, avatar_url FROM users WHERE email = ? LIMIT 1',
        [SMART_BOT_EMAIL]
    );

    return created[0];
};

const buildGeminiChatHistory = (messages, botUserId) => {
    const normalized = [];

    for (const msg of messages) {
        const role = Number(msg.sender_id) === Number(botUserId) ? 'model' : 'user';
        const text =
            msg.type === 'image'
                ? '[Người dùng đã gửi một hình ảnh]'
                : String(msg.content || '').trim();

        if (!text) continue;

        if (normalized.length > 0 && normalized[normalized.length - 1].role === role) {
            normalized[normalized.length - 1].parts[0].text += '\n' + text;
        } else {
            normalized.push({
                role,
                parts: [{ text }]
            });
        }
    }

    while (normalized.length > 0 && normalized[0].role === 'model') {
        normalized.shift();
    }

    return normalized;
};

// Kiểm tra chặt chẽ cấu trúc JSON trích xuất việc cần làm mà Gemini trả về (Tính năng 5)
// Nếu bỏ hàm kiểm tra này: AI trả thiếu trường title, sai kiểu dữ liệu hoặc chuỗi quá dài có thể làm lỗi MySQL hoặc crash Flutter.
const validateExtractedTasksPayload = (aiResult) => {
    if (!aiResult || typeof aiResult !== 'object' || Array.isArray(aiResult)) {
        throw new AiServiceError(
            502,
            'AI trả về dữ liệu chưa đúng cấu trúc JSON, vui lòng thử lại sau.',
            `Expected object with tasks array, got: ${JSON.stringify(aiResult).slice(0, 200)}`
        );
    }

    if (!Array.isArray(aiResult.tasks)) {
        throw new AiServiceError(
            502,
            'AI trả về dữ liệu thiếu danh sách công việc, vui lòng thử lại sau.',
            `Missing tasks array in Gemini response: ${JSON.stringify(aiResult).slice(0, 200)}`
        );
    }

    const validatedTasks = [];

    for (const item of aiResult.tasks) {
        if (!item || typeof item !== 'object' || Array.isArray(item)) {
            continue;
        }

        const rawTitle = typeof item.title === 'string' ? item.title.trim() : '';
        if (!rawTitle) {
            continue;
        }

        const rawDueTime =
            typeof item.due_time_text === 'string' && item.due_time_text.trim().length > 0
                ? item.due_time_text.trim().slice(0, 100)
                : null;

        const rawNote =
            typeof item.note === 'string' && item.note.trim().length > 0
                ? item.note.trim().slice(0, 1000)
                : null;

        validatedTasks.push({
            title: rawTitle.slice(0, 255),
            due_time_text: rawDueTime,
            note: rawNote
        });

        // Giới hạn tối đa 10 mục mỗi lần trích xuất để giao diện xác nhận gọn gàng
        if (validatedTasks.length >= 10) {
            break;
        }
    }

    return validatedTasks;
};

// ==========================================
// [Phần C] GET /api/ai/health — Kiểm tra kết nối Gemini API (STEP 1)
// ==========================================
const checkAiHealth = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const prompt = buildHealthCheckPrompt();

        const aiReply = await callGemini({
            userId: currentUserId,
            prompt,
            temperature: 0.2
        });

        return res.status(200).json({
            success: true,
            model: process.env.GEMINI_MODEL,
            reply: aiReply
        });
    } catch (error) {
        return handleAiError(res, error, 'checkAiHealth');
    }
};

// ==========================================
// [Phần D] GET /api/ai/models — Liệt kê các model hỗ trợ generateContent
// ==========================================
const getAvailableModels = async (req, res) => {
    try {
        const models = await listAvailableModels();
        return res.status(200).json({
            success: true,
            currentModelInEnv: process.env.GEMINI_MODEL || '',
            count: models.length,
            models
        });
    } catch (error) {
        return handleAiError(res, error, 'getAvailableModels');
    }
};

// ==========================================
// [Phần E] POST /api/ai/smart-replies — Tính năng 1: Gợi ý 3 câu trả lời nhanh
// ==========================================
const getSmartReplies = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const conversationId = Number(req.body?.conversationId);

        if (!Number.isInteger(conversationId) || conversationId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Thiếu hoặc sai định dạng conversationId.'
            });
        }

        const [convRows] = await db.query(
            'SELECT id FROM conversations WHERE id = ?',
            [conversationId]
        );
        if (convRows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Cuộc trò chuyện không tồn tại.'
            });
        }

        const memberRecord = await verifyConversationMember(conversationId, currentUserId);
        if (!memberRecord) {
            return res.status(403).json({
                success: false,
                message: 'Bạn không có quyền truy cập cuộc trò chuyện này.'
            });
        }

        const [userRows] = await db.query(
            'SELECT username FROM users WHERE id = ?',
            [currentUserId]
        );
        const currentUserName = userRows.length > 0 ? userRows[0].username : 'Người dùng';

        const [recentRows] = await db.query(
            `SELECT m.id, m.sender_id, u.username AS sender_name, m.content, m.type, m.created_at
             FROM messages m
             JOIN users u ON m.sender_id = u.id
             WHERE m.conversation_id = ?
             ORDER BY m.created_at DESC, m.id DESC
             LIMIT 10`,
            [conversationId]
        );

        if (recentRows.length === 0) {
            return res.status(200).json({
                success: true,
                conversationId,
                basedOnMessageCount: 0,
                suggestions: [
                    'Chào bạn!',
                    'Hôm nay bạn thế nào?',
                    'Có chuyện gì mới không?'
                ]
            });
        }

        const orderedMessages = recentRows.reverse().map((msg) => ({
            ...msg,
            isCurrentUser: Number(msg.sender_id) === Number(currentUserId)
        }));

        const prompt = buildSmartRepliesPrompt(currentUserName, orderedMessages);
        const aiResult = await callGemini({
            userId: currentUserId,
            prompt,
            expectJson: true,
            temperature: 0.7
        });

        let rawList = [];
        if (aiResult && Array.isArray(aiResult.suggestions)) {
            rawList = aiResult.suggestions;
        } else if (Array.isArray(aiResult)) {
            rawList = aiResult;
        }

        const cleanSuggestions = rawList
            .filter((item) => typeof item === 'string' && item.trim().length > 0)
            .map((item) => item.trim())
            .slice(0, 3);

        if (cleanSuggestions.length === 0) {
            throw new AiServiceError(
                502,
                'AI chưa tạo được gợi ý phù hợp, vui lòng thử lại sau.',
                `Invalid smart-replies payload: ${JSON.stringify(aiResult).slice(0, 200)}`
            );
        }

        return res.status(200).json({
            success: true,
            conversationId,
            basedOnMessageCount: orderedMessages.length,
            suggestions: cleanSuggestions
        });
    } catch (error) {
        return handleAiError(res, error, 'getSmartReplies');
    }
};

// ==========================================
// [Phần F] POST /api/ai/mark-read — Cập nhật mốc tin nhắn cuối cùng đã xem
// ==========================================
const markConversationRead = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const conversationId = Number(req.body?.conversationId);
        const hasCustomMessageId =
            req.body?.lastMessageId !== undefined && req.body?.lastMessageId !== null;

        if (!Number.isInteger(conversationId) || conversationId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Thiếu hoặc sai định dạng conversationId.'
            });
        }

        const [convRows] = await db.query(
            'SELECT id FROM conversations WHERE id = ?',
            [conversationId]
        );
        if (convRows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Cuộc trò chuyện không tồn tại.'
            });
        }

        const memberRecord = await verifyConversationMember(conversationId, currentUserId);
        if (!memberRecord) {
            return res.status(403).json({
                success: false,
                message: 'Bạn không có quyền truy cập cuộc trò chuyện này.'
            });
        }

        let targetLastReadId = null;

        if (hasCustomMessageId) {
            const parsedId = Number(req.body.lastMessageId);
            if (!Number.isInteger(parsedId) || parsedId < 0) {
                return res.status(400).json({
                    success: false,
                    message: 'lastMessageId phải là số nguyên không âm.'
                });
            }
            targetLastReadId = parsedId;
        } else {
            const [[maxRow]] = await db.query(
                'SELECT MAX(id) AS maxId FROM messages WHERE conversation_id = ?',
                [conversationId]
            );
            targetLastReadId = maxRow?.maxId ? Number(maxRow.maxId) : 0;
        }

        await db.query(
            `UPDATE conversation_members
             SET last_read_message_id = ?
             WHERE conversation_id = ? AND user_id = ?`,
            [targetLastReadId, conversationId, currentUserId]
        );

        return res.status(200).json({
            success: true,
            conversationId,
            lastReadMessageId: targetLastReadId
        });
    } catch (error) {
        return handleAiError(res, error, 'markConversationRead');
    }
};

// ==========================================
// [Phần G] POST /api/ai/summarize — Tính năng 2: Tóm tắt cuộc trò chuyện / "Bỏ lỡ gì" (Có Cache)
// ==========================================
const summarizeConversation = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const conversationId = Number(req.body?.conversationId);
        const mode = req.body?.mode ? String(req.body.mode).trim().toLowerCase() : 'recent';

        if (!Number.isInteger(conversationId) || conversationId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Thiếu hoặc sai định dạng conversationId.'
            });
        }

        if (mode !== 'recent' && mode !== 'missed') {
            return res.status(400).json({
                success: false,
                message: 'Chế độ mode không hợp lệ (chỉ chấp nhận "recent" hoặc "missed").'
            });
        }

        const [convRows] = await db.query(
            'SELECT id, type, name FROM conversations WHERE id = ?',
            [conversationId]
        );
        if (convRows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Cuộc trò chuyện không tồn tại.'
            });
        }
        const conversation = convRows[0];

        const memberRecord = await verifyConversationMember(conversationId, currentUserId);
        if (!memberRecord) {
            return res.status(403).json({
                success: false,
                message: 'Bạn không có quyền truy cập cuộc trò chuyện này.'
            });
        }

        let messageRows = [];
        const lastReadId = memberRecord.last_read_message_id
            ? Number(memberRecord.last_read_message_id)
            : 0;

        if (mode === 'missed') {
            const [missedRows] = await db.query(
                `SELECT m.id, m.sender_id, u.username AS sender_name, m.content, m.type, m.created_at
                 FROM messages m
                 JOIN users u ON m.sender_id = u.id
                 WHERE m.conversation_id = ? AND m.id > ?
                 ORDER BY m.id DESC
                 LIMIT 50`,
                [conversationId, lastReadId]
            );
            messageRows = missedRows;
        } else {
            const [recentRows] = await db.query(
                `SELECT m.id, m.sender_id, u.username AS sender_name, m.content, m.type, m.created_at
                 FROM messages m
                 JOIN users u ON m.sender_id = u.id
                 WHERE m.conversation_id = ?
                 ORDER BY m.id DESC
                 LIMIT 30`,
                [conversationId]
            );
            messageRows = recentRows;
        }

        if (messageRows.length === 0) {
            const emptySummaryText =
                mode === 'missed'
                    ? 'Bạn đã xem hết tất cả tin nhắn, chưa bỏ lỡ tin nhắn mới nào!'
                    : 'Cuộc trò chuyện chưa có tin nhắn nào để tóm tắt.';

            return res.status(200).json({
                success: true,
                conversationId,
                mode,
                fromCache: false,
                messageCount: 0,
                lastReadMessageId: lastReadId,
                summary: emptySummaryText
            });
        }

        const orderedMessages = messageRows.reverse();
        const startMessageId = Number(orderedMessages[0].id);
        const lastMessageId = Number(orderedMessages[orderedMessages.length - 1].id);

        const [cacheRows] = await db.query(
            `SELECT summary_text, message_count, updated_at
             FROM ai_summary_cache
             WHERE conversation_id = ?
               AND summary_mode = ?
               AND start_message_id = ?
               AND last_message_id = ?
             LIMIT 1`,
            [conversationId, mode, startMessageId, lastMessageId]
        );

        if (cacheRows.length > 0) {
            return res.status(200).json({
                success: true,
                conversationId,
                mode,
                fromCache: true,
                messageCount: orderedMessages.length,
                startMessageId,
                lastMessageId,
                lastReadMessageId: lastReadId,
                summary: cacheRows[0].summary_text
            });
        }

        const conversationLabel =
            conversation.type === 'group' && conversation.name
                ? `Nhóm chat "${conversation.name}"`
                : 'Cuộc trò chuyện cá nhân 1-1';

        const prompt = buildSummaryPrompt({
            conversationLabel,
            mode,
            messages: orderedMessages
        });

        const summaryText = await callGemini({
            userId: currentUserId,
            prompt,
            temperature: 0.3
        });

        await db.query(
            `INSERT INTO ai_summary_cache
                (conversation_id, summary_mode, start_message_id, last_message_id, message_count, summary_text)
             VALUES (?, ?, ?, ?, ?, ?)
             ON DUPLICATE KEY UPDATE
                message_count = VALUES(message_count),
                summary_text = VALUES(summary_text),
                updated_at = CURRENT_TIMESTAMP`,
            [
                conversationId,
                mode,
                startMessageId,
                lastMessageId,
                orderedMessages.length,
                summaryText
            ]
        );

        return res.status(200).json({
            success: true,
            conversationId,
            mode,
            fromCache: false,
            messageCount: orderedMessages.length,
            startMessageId,
            lastMessageId,
            lastReadMessageId: lastReadId,
            summary: summaryText
        });
    } catch (error) {
        return handleAiError(res, error, 'summarizeConversation');
    }
};

// ==========================================
// [Phần H] POST /api/ai/translate — Tính năng 3: Dịch tin nhắn (Có Cache)
// ==========================================
const translateMessage = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const messageId = Number(req.body?.messageId);
        const targetLang = req.body?.targetLang
            ? String(req.body.targetLang).trim().toLowerCase()
            : '';

        if (!Number.isInteger(messageId) || messageId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Thiếu hoặc sai định dạng messageId.'
            });
        }

        if (!SUPPORTED_TRANSLATE_LANGS[targetLang]) {
            return res.status(400).json({
                success: false,
                message: 'Ngôn ngữ đích không hợp lệ (hỗ trợ: vi, en, ja, ko).'
            });
        }

        const [msgRows] = await db.query(
            'SELECT id, conversation_id, content, type FROM messages WHERE id = ?',
            [messageId]
        );

        if (msgRows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Tin nhắn không tồn tại hoặc đã bị xóa.'
            });
        }

        const msg = msgRows[0];

        const memberRecord = await verifyConversationMember(msg.conversation_id, currentUserId);
        if (!memberRecord) {
            return res.status(403).json({
                success: false,
                message: 'Bạn không có quyền xem hoặc dịch tin nhắn này.'
            });
        }

        if (msg.type === 'image') {
            return res.status(400).json({
                success: false,
                message: 'Chỉ hỗ trợ dịch tin nhắn văn bản, không áp dụng cho hình ảnh.'
            });
        }

        const originalText = msg.content ? String(msg.content).trim() : '';
        if (!originalText) {
            return res.status(400).json({
                success: false,
                message: 'Tin nhắn không có nội dung văn bản để dịch.'
            });
        }

        const targetLangName = SUPPORTED_TRANSLATE_LANGS[targetLang];

        const [cacheRows] = await db.query(
            `SELECT translated_text
             FROM message_translations
             WHERE message_id = ? AND target_lang = ?
             LIMIT 1`,
            [messageId, targetLang]
        );

        if (cacheRows.length > 0) {
            return res.status(200).json({
                success: true,
                messageId,
                conversationId: Number(msg.conversation_id),
                targetLang,
                targetLangName,
                fromCache: true,
                originalText,
                translatedText: cacheRows[0].translated_text
            });
        }

        const prompt = buildTranslatePrompt({
            content: originalText,
            targetLangName
        });

        const translatedText = await callGemini({
            userId: currentUserId,
            prompt,
            temperature: 0.2
        });

        await db.query(
            `INSERT INTO message_translations (message_id, target_lang, translated_text)
             VALUES (?, ?, ?)
             ON DUPLICATE KEY UPDATE translated_text = VALUES(translated_text)`,
            [messageId, targetLang, translatedText]
        );

        return res.status(200).json({
            success: true,
            messageId,
            conversationId: Number(msg.conversation_id),
            targetLang,
            targetLangName,
            fromCache: false,
            originalText,
            translatedText
        });
    } catch (error) {
        return handleAiError(res, error, 'translateMessage');
    }
};

// ==========================================
// [Phần I] POST /api/ai/bot/conversation — Tính năng 4A: Lấy/tạo phòng chat riêng với Smart Bot
// ==========================================
const getOrCreateBotConversation = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const botUser = await ensureSmartBotUser();

        const [existingChats] = await db.query(
            `SELECT c.id, cm1.is_favorite
             FROM conversations c
             JOIN conversation_members cm1 ON c.id = cm1.conversation_id
             JOIN conversation_members cm2 ON c.id = cm2.conversation_id
             WHERE c.type = 'private'
               AND cm1.user_id = ?
               AND cm2.user_id = ?
             LIMIT 1`,
            [currentUserId, botUser.id]
        );

        if (existingChats.length > 0) {
            return res.status(200).json({
                success: true,
                conversationId: Number(existingChats[0].id),
                isFavorite: Boolean(existingChats[0].is_favorite),
                botUser: {
                    id: Number(botUser.id),
                    username: botUser.username,
                    email: botUser.email
                }
            });
        }

        const connection = await db.getConnection();
        await connection.beginTransaction();

        try {
            const [newConv] = await connection.query(
                `INSERT INTO conversations (type, name) VALUES ('private', NULL)`
            );
            const newConversationId = newConv.insertId;

            await connection.query(
                `INSERT INTO conversation_members (conversation_id, user_id) VALUES (?, ?), (?, ?)`,
                [newConversationId, currentUserId, newConversationId, botUser.id]
            );

            await connection.query(
                `INSERT INTO messages (conversation_id, sender_id, content, type)
                 VALUES (?, ?, ?, 'ai')`,
                [
                    newConversationId,
                    botUser.id,
                    'Xin chào! Mình là Smart Bot AI 🤖. Bạn cần mình giải đáp, viết nội dung hay lên ý tưởng gì hôm nay?'
                ]
            );

            await connection.commit();
            connection.release();

            return res.status(201).json({
                success: true,
                conversationId: Number(newConversationId),
                isFavorite: false,
                botUser: {
                    id: Number(botUser.id),
                    username: botUser.username,
                    email: botUser.email
                }
            });
        } catch (txErr) {
            await connection.rollback();
            connection.release();
            throw txErr;
        }
    } catch (error) {
        return handleAiError(res, error, 'getOrCreateBotConversation');
    }
};

// ==========================================
// [Phần J] POST /api/ai/bot/chat — Tính năng 4B: Chat với Smart Bot
// ==========================================
const chatWithSmartBot = async (req, res) => {
    const io = req.app.get('io');
    let conversationIdForTyping = null;
    let typingStarted = false;
    let savedUserMessage = null;

    try {
        const currentUserId = req.user.userId;
        const conversationId = Number(req.body?.conversationId);
        const content = req.body?.content ? String(req.body.content).trim() : '';

        if (!Number.isInteger(conversationId) || conversationId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Thiếu hoặc sai định dạng conversationId.'
            });
        }

        if (!content) {
            return res.status(400).json({
                success: false,
                message: 'Vui lòng nhập nội dung tin nhắn gửi tới Smart Bot.'
            });
        }

        if (content.length > 2000) {
            return res.status(400).json({
                success: false,
                message: 'Tin nhắn quá dài (tối đa 2000 ký tự).'
            });
        }

        const botUser = await ensureSmartBotUser();
        const [convRows] = await db.query(
            'SELECT id, type FROM conversations WHERE id = ?',
            [conversationId]
        );
        if (convRows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Cuộc trò chuyện không tồn tại.'
            });
        }

        const userMember = await verifyConversationMember(conversationId, currentUserId);
        const botMember = await verifyConversationMember(conversationId, botUser.id);
        if (!userMember || !botMember || convRows[0].type !== 'private') {
            return res.status(403).json({
                success: false,
                message: 'Cuộc trò chuyện này không phải phòng chat riêng của bạn với Smart Bot.'
            });
        }

        const [userRows] = await db.query(
            'SELECT username FROM users WHERE id = ?',
            [currentUserId]
        );
        const currentUserName = userRows.length > 0 ? userRows[0].username : 'Bạn';

        const [insertUserRes] = await db.query(
            `INSERT INTO messages (conversation_id, sender_id, content, type)
             VALUES (?, ?, ?, 'text')`,
            [conversationId, currentUserId, content]
        );

        savedUserMessage = {
            id: Number(insertUserRes.insertId),
            conversation_id: conversationId,
            sender_id: Number(currentUserId),
            sender_name: currentUserName,
            content,
            type: 'text',
            created_at: new Date()
        };

        const roomName = `conversation_${conversationId}`;
        conversationIdForTyping = conversationId;

        if (io) {
            io.to(roomName).emit('receive_message', savedUserMessage);
            io.to(roomName).emit('bot_typing', {
                conversationId,
                isTyping: true
            });
            typingStarted = true;
        }

        const [historyRows] = await db.query(
            `SELECT id, sender_id, content, type
             FROM messages
             WHERE conversation_id = ? AND id < ?
             ORDER BY id DESC
             LIMIT 15`,
            [conversationId, savedUserMessage.id]
        );

        const orderedHistoryRows = historyRows.reverse();
        const history = buildGeminiChatHistory(orderedHistoryRows, botUser.id);

        let finalPrompt = content;
        if (history.length > 0 && history[history.length - 1].role === 'user') {
            const previousUserTurn = history.pop();
            finalPrompt = `${previousUserTurn.parts[0].text}\n${content}`;
        }

        const botReplyText = await callGemini({
            userId: currentUserId,
            prompt: finalPrompt,
            systemInstruction: buildSmartBotSystemInstruction(currentUserName),
            history,
            temperature: 0.7
        });

        const [insertBotRes] = await db.query(
            `INSERT INTO messages (conversation_id, sender_id, content, type)
             VALUES (?, ?, ?, 'ai')`,
            [conversationId, botUser.id, botReplyText]
        );

        const savedBotMessage = {
            id: Number(insertBotRes.insertId),
            conversation_id: conversationId,
            sender_id: Number(botUser.id),
            sender_name: botUser.username,
            content: botReplyText,
            type: 'ai',
            created_at: new Date()
        };

        if (io) {
            io.to(roomName).emit('bot_typing', {
                conversationId,
                isTyping: false
            });
            typingStarted = false;
            io.to(roomName).emit('receive_message', savedBotMessage);
        }

        return res.status(201).json({
            success: true,
            conversationId,
            contextMessagesUsed: orderedHistoryRows.length,
            userMessage: savedUserMessage,
            botMessage: savedBotMessage
        });
    } catch (error) {
        if (io && typingStarted && conversationIdForTyping !== null) {
            io.to(`conversation_${conversationIdForTyping}`).emit('bot_typing', {
                conversationId: conversationIdForTyping,
                isTyping: false
            });
        }

        if (error instanceof AiServiceError) {
            console.error(`⚠️ [chatWithSmartBot] ${error.debugDetail}`);
            return res.status(error.statusCode).json({
                success: false,
                message: error.userMessage,
                userMessage: savedUserMessage
            });
        }

        console.error('❌ [chatWithSmartBot] Lỗi không xác định:', error);
        return res.status(500).json({
            success: false,
            message: 'Smart Bot đang bận, vui lòng thử lại sau.',
            userMessage: savedUserMessage
        });
    }
};

// ==========================================
// [Phần K] POST /api/ai/extract-tasks — Tính năng 5A: AI đọc tin nhắn / hội thoại & trích xuất JSON việc cần làm
// ==========================================
// Lưu ý: API này CHỈ trích xuất và kiểm tra JSON trả về cho người dùng xem trước, CHƯA tự động lưu vào MySQL.
const extractTasks = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const hasMessageId = req.body?.messageId !== undefined && req.body?.messageId !== null;
        const hasConversationId =
            req.body?.conversationId !== undefined && req.body?.conversationId !== null;

        if (!hasMessageId && !hasConversationId) {
            return res.status(400).json({
                success: false,
                message: 'Vui lòng cung cấp messageId hoặc conversationId để trích xuất việc cần làm.'
            });
        }

        let sourceType = 'message';
        let resolvedConversationId = null;
        let resolvedMessageId = null;
        let sourceText = '';

        // Nhánh 1: Trích xuất từ 1 tin nhắn cụ thể
        if (hasMessageId) {
            const messageId = Number(req.body.messageId);
            if (!Number.isInteger(messageId) || messageId <= 0) {
                return res.status(400).json({
                    success: false,
                    message: 'Sai định dạng messageId.'
                });
            }

            const [msgRows] = await db.query(
                `SELECT m.id, m.conversation_id, u.username AS sender_name, m.content, m.type
                 FROM messages m
                 JOIN users u ON m.sender_id = u.id
                 WHERE m.id = ?`,
                [messageId]
            );

            if (msgRows.length === 0) {
                return res.status(404).json({
                    success: false,
                    message: 'Tin nhắn không tồn tại hoặc đã bị xóa.'
                });
            }

            const msg = msgRows[0];
            const memberRecord = await verifyConversationMember(msg.conversation_id, currentUserId);
            if (!memberRecord) {
                return res.status(403).json({
                    success: false,
                    message: 'Bạn không có quyền truy cập tin nhắn này.'
                });
            }

            if (msg.type === 'image') {
                return res.status(400).json({
                    success: false,
                    message: 'Chỉ hỗ trợ trích xuất việc cần làm từ tin nhắn văn bản.'
                });
            }

            const cleanContent = msg.content ? String(msg.content).trim() : '';
            if (!cleanContent) {
                return res.status(200).json({
                    success: true,
                    sourceType: 'message',
                    conversationId: Number(msg.conversation_id),
                    messageId: Number(msg.id),
                    tasks: [],
                    message: 'Tin nhắn trống, không có việc cần làm nào.'
                });
            }

            sourceType = 'message';
            resolvedConversationId = Number(msg.conversation_id);
            resolvedMessageId = Number(msg.id);
            sourceText = `${msg.sender_name}: ${cleanContent}`;
        } else {
            // Nhánh 2: Trích xuất từ tối đa 15 tin nhắn văn bản gần nhất của cuộc trò chuyện
            const conversationId = Number(req.body.conversationId);
            if (!Number.isInteger(conversationId) || conversationId <= 0) {
                return res.status(400).json({
                    success: false,
                    message: 'Sai định dạng conversationId.'
                });
            }

            const [convRows] = await db.query(
                'SELECT id FROM conversations WHERE id = ?',
                [conversationId]
            );
            if (convRows.length === 0) {
                return res.status(404).json({
                    success: false,
                    message: 'Cuộc trò chuyện không tồn tại.'
                });
            }

            const memberRecord = await verifyConversationMember(conversationId, currentUserId);
            if (!memberRecord) {
                return res.status(403).json({
                    success: false,
                    message: 'Bạn không có quyền truy cập cuộc trò chuyện này.'
                });
            }

            const [recentRows] = await db.query(
                `SELECT m.id, u.username AS sender_name, m.content, m.type
                 FROM messages m
                 JOIN users u ON m.sender_id = u.id
                 WHERE m.conversation_id = ? AND m.type != 'image'
                 ORDER BY m.id DESC
                 LIMIT 15`,
                [conversationId]
            );

            if (recentRows.length === 0) {
                return res.status(200).json({
                    success: true,
                    sourceType: 'conversation',
                    conversationId,
                    messageId: null,
                    tasks: [],
                    message: 'Cuộc trò chuyện chưa có tin nhắn văn bản nào để trích xuất.'
                });
            }

            const orderedRows = recentRows.reverse();
            sourceType = 'conversation';
            resolvedConversationId = conversationId;
            resolvedMessageId = null;
            sourceText = orderedRows
                .map((row) => `${row.sender_name}: ${String(row.content || '').trim()}`)
                .join('\n');
        }

        // Lấy ngày giờ hiện tại theo múi giờ Việt Nam để AI suy luận "hôm nay / ngày mai"
        const currentDateTimeText = new Date().toLocaleString('vi-VN', {
            timeZone: 'Asia/Ho_Chi_Minh',
            weekday: 'long',
            year: 'numeric',
            month: '2-digit',
            day: '2-digit',
            hour: '2-digit',
            minute: '2-digit'
        });

        const prompt = buildExtractTasksPrompt({
            currentDateTimeText,
            sourceText
        });

        // Gọi Gemini với expectJson: true (tự parse JSON an toàn)
        const aiResult = await callGemini({
            userId: currentUserId,
            prompt,
            expectJson: true,
            temperature: 0.2
        });

        // Kiểm tra chặt cấu trúc JSON trước khi dùng / trả về Flutter
        const validatedTasks = validateExtractedTasksPayload(aiResult);

        return res.status(200).json({
            success: true,
            sourceType,
            conversationId: resolvedConversationId,
            messageId: resolvedMessageId,
            tasks: validatedTasks,
            message:
                validatedTasks.length > 0
                    ? `Đã phát hiện ${validatedTasks.length} việc cần làm / lịch hẹn.`
                    : 'Không phát hiện việc cần làm hoặc lịch hẹn nào trong nội dung này.'
        });
    } catch (error) {
        return handleAiError(res, error, 'extractTasks');
    }
};

// ==========================================
// [Phần L] POST /api/ai/tasks — Tính năng 5B: Lưu nhắc việc vào MySQL sau khi user bấm xác nhận
// ==========================================
// Hỗ trợ lưu 1 việc ({ title, due_time_text, note, conversationId, messageId })
// hoặc lưu nhiều việc cùng lúc ({ conversationId, messageId, tasks: [...] }).
const createTasks = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const rawItems = Array.isArray(req.body?.tasks) ? req.body.tasks : [req.body];

        if (rawItems.length === 0) {
            return res.status(400).json({
                success: false,
                message: 'Danh sách việc cần lưu không được để trống.'
            });
        }

        const defaultConversationId = req.body?.conversationId ?? null;
        const defaultMessageId = req.body?.messageId ?? null;
        const preparedItems = [];

        for (const item of rawItems) {
            if (!item || typeof item !== 'object') {
                return res.status(400).json({
                    success: false,
                    message: 'Dữ liệu công việc không hợp lệ.'
                });
            }

            const title = typeof item.title === 'string' ? item.title.trim() : '';
            if (!title) {
                return res.status(400).json({
                    success: false,
                    message: 'Tiêu đề việc cần làm (title) không được để trống.'
                });
            }

            // Chấp nhận cả snake_case (due_time_text) lẫn camelCase (dueTimeText) cho tiện
            const rawDue = item.due_time_text ?? item.dueTimeText ?? null;
            const dueTimeText =
                typeof rawDue === 'string' && rawDue.trim().length > 0
                    ? rawDue.trim().slice(0, 100)
                    : null;

            const rawNote = item.note ?? null;
            const note =
                typeof rawNote === 'string' && rawNote.trim().length > 0
                    ? rawNote.trim().slice(0, 1000)
                    : null;

            const convIdRaw = item.conversationId ?? item.conversation_id ?? defaultConversationId;
            const msgIdRaw = item.messageId ?? item.message_id ?? defaultMessageId;

            let validConvId = null;
            let validMsgId = null;

            if (convIdRaw !== null && convIdRaw !== undefined && convIdRaw !== '') {
                const parsedConvId = Number(convIdRaw);
                if (!Number.isInteger(parsedConvId) || parsedConvId <= 0) {
                    return res.status(400).json({
                        success: false,
                        message: 'conversationId không hợp lệ.'
                    });
                }
                const memberRecord = await verifyConversationMember(parsedConvId, currentUserId);
                if (!memberRecord) {
                    return res.status(403).json({
                        success: false,
                        message: 'Bạn không thuộc cuộc trò chuyện được gắn với công việc này.'
                    });
                }
                validConvId = parsedConvId;
            }

            if (msgIdRaw !== null && msgIdRaw !== undefined && msgIdRaw !== '') {
                const parsedMsgId = Number(msgIdRaw);
                if (Number.isInteger(parsedMsgId) && parsedMsgId > 0) {
                    const [msgRows] = await db.query(
                        'SELECT id, conversation_id FROM messages WHERE id = ?',
                        [parsedMsgId]
                    );
                    if (msgRows.length > 0) {
                        const msgConvId = Number(msgRows[0].conversation_id);
                        const memberRecord = await verifyConversationMember(msgConvId, currentUserId);
                        if (memberRecord) {
                            validMsgId = parsedMsgId;
                            if (validConvId === null) {
                                validConvId = msgConvId;
                            }
                        }
                    }
                }
            }

            preparedItems.push({
                title: title.slice(0, 255),
                due_time_text: dueTimeText,
                note,
                conversation_id: validConvId,
                message_id: validMsgId
            });
        }

        const connection = await db.getConnection();
        await connection.beginTransaction();

        try {
            const insertedIds = [];

            for (const task of preparedItems) {
                const [insertRes] = await connection.query(
                    `INSERT INTO user_tasks (user_id, conversation_id, message_id, title, due_time_text, note)
                     VALUES (?, ?, ?, ?, ?, ?)`,
                    [
                        currentUserId,
                        task.conversation_id,
                        task.message_id,
                        task.title,
                        task.due_time_text,
                        task.note
                    ]
                );
                insertedIds.push(Number(insertRes.insertId));
            }

            await connection.commit();
            connection.release();

            const placeholders = insertedIds.map(() => '?').join(',');
            const [createdRows] = await db.query(
                `SELECT id, user_id, conversation_id, message_id, title, due_time_text, note, is_completed, created_at
                 FROM user_tasks
                 WHERE id IN (${placeholders})
                 ORDER BY id ASC`,
                insertedIds
            );

            return res.status(201).json({
                success: true,
                message: `Đã lưu ${createdRows.length} nhắc việc thành công!`,
                tasks: createdRows
            });
        } catch (txErr) {
            await connection.rollback();
            connection.release();
            throw txErr;
        }
    } catch (error) {
        return handleAiError(res, error, 'createTasks');
    }
};

// ==========================================
// [Phần M] GET /api/ai/tasks — Tính năng 5C: Lấy danh sách nhắc việc của chính user
// ==========================================
const getUserTasks = async (req, res) => {
    try {
        const currentUserId = req.user.userId;

        // Sắp xếp việc chưa xong (is_completed = 0) lên trên, mới tạo lên đầu
        const [rows] = await db.query(
            `SELECT id, user_id, conversation_id, message_id, title, due_time_text, note, is_completed, created_at
             FROM user_tasks
             WHERE user_id = ?
             ORDER BY is_completed ASC, created_at DESC, id DESC`,
            [currentUserId]
        );

        return res.status(200).json({
            success: true,
            count: rows.length,
            tasks: rows
        });
    } catch (error) {
        return handleAiError(res, error, 'getUserTasks');
    }
};

// ==========================================
// [Phần N] PUT /api/ai/tasks/:taskId/toggle — Tính năng 5D: Đánh dấu hoàn thành / chưa hoàn thành
// ==========================================
const toggleTaskCompleted = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const taskId = Number(req.params.taskId);

        if (!Number.isInteger(taskId) || taskId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Sai định dạng taskId.'
            });
        }

        // Chỉ cho phép sửa nhắc việc của chính mình (AND user_id = ?)
        const [rows] = await db.query(
            'SELECT id, is_completed FROM user_tasks WHERE id = ? AND user_id = ?',
            [taskId, currentUserId]
        );

        if (rows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'Không tìm thấy nhắc việc này.'
            });
        }

        const newStatus = rows[0].is_completed ? 0 : 1;

        await db.query(
            'UPDATE user_tasks SET is_completed = ? WHERE id = ? AND user_id = ?',
            [newStatus, taskId, currentUserId]
        );

        const [updatedRows] = await db.query(
            `SELECT id, user_id, conversation_id, message_id, title, due_time_text, note, is_completed, created_at
             FROM user_tasks
             WHERE id = ? AND user_id = ?`,
            [taskId, currentUserId]
        );

        return res.status(200).json({
            success: true,
            message: newStatus ? 'Đã đánh dấu hoàn thành!' : 'Đã chuyển về chưa hoàn thành.',
            task: updatedRows[0]
        });
    } catch (error) {
        return handleAiError(res, error, 'toggleTaskCompleted');
    }
};

// ==========================================
// [Phần O] DELETE /api/ai/tasks/:taskId — Tính năng 5E: Xóa 1 nhắc việc của chính mình
// ==========================================
const deleteTask = async (req, res) => {
    try {
        const currentUserId = req.user.userId;
        const taskId = Number(req.params.taskId);

        if (!Number.isInteger(taskId) || taskId <= 0) {
            return res.status(400).json({
                success: false,
                message: 'Sai định dạng taskId.'
            });
        }

        const [result] = await db.query(
            'DELETE FROM user_tasks WHERE id = ? AND user_id = ?',
            [taskId, currentUserId]
        );

        if (result.affectedRows === 0) {
            return res.status(404).json({
                success: false,
                message: 'Không tìm thấy nhắc việc cần xóa.'
            });
        }

        return res.status(200).json({
            success: true,
            message: 'Đã xóa nhắc việc thành công!',
            taskId
        });
    } catch (error) {
        return handleAiError(res, error, 'deleteTask');
    }
};

module.exports = {
    verifyConversationMember,
    handleAiError,
    checkAiHealth,
    getAvailableModels,
    getSmartReplies,
    markConversationRead,
    summarizeConversation,
    translateMessage,
    getOrCreateBotConversation,
    chatWithSmartBot,
    extractTasks,
    createTasks,
    getUserTasks,
    toggleTaskCompleted,
    deleteTask
};