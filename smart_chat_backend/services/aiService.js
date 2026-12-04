// File này là SERVICE DUY NHẤT gọi trực tiếp Google Gemini REST API.
// Dữ liệu đi: aiController -> aiService (rate limit + timeout + tự động chuyển model dự phòng nếu quá tải) -> Google Gemini API -> aiController.
// Nếu xóa file này: Toàn bộ 5 tính năng AI của Backend sẽ không thể giao tiếp với Gemini.

require('dotenv').config();

// ==========================================
// [Phần A] Lớp lỗi riêng cho AI (giúp Controller trả mã HTTP và thông báo thân thiện)
// ==========================================
class AiServiceError extends Error {
    constructor(statusCode, userMessage, debugDetail = '', isRetryable = false) {
        super(userMessage);
        this.name = 'AiServiceError';
        this.statusCode = statusCode;       // Mã HTTP trả về cho Flutter (429, 503, 504...)
        this.userMessage = userMessage;     // Câu tiếng Việt thân thiện để hiện trên UI
        this.debugDetail = debugDetail;     // Chi tiết kỹ thuật chỉ in ở Terminal Backend
        this.isRetryable = isRetryable;     // true nếu lỗi quá tải tạm thời -> cho phép thử sang model dự phòng
    }
}

// ==========================================
// [Phần B] Rate Limiter theo từng userId (Chống spam làm hết quota miễn phí)
// ==========================================
// Lưu danh sách mốc thời gian gọi AI của từng user
const userRequestTimestamps = new Map();
const RATE_LIMIT_WINDOW_MS = 60 * 1000; // Khung thời gian: 1 phút (60.000 ms)
const RATE_LIMIT_MAX_REQUESTS = 10;     // Tối đa 10 lần gọi AI / 1 phút / mỗi user

const checkRateLimit = (userId) => {
    // Nếu bỏ qua hàm này, một user bấm nút liên tục có thể làm cạn quota API của cả đồ án
    const key = String(userId || 'anonymous');
    const now = Date.now();

    const previousTimestamps = userRequestTimestamps.get(key) || [];
    const recentTimestamps = previousTimestamps.filter(
        (timestamp) => now - timestamp < RATE_LIMIT_WINDOW_MS
    );

    if (recentTimestamps.length >= RATE_LIMIT_MAX_REQUESTS) {
        throw new AiServiceError(
            429,
            'Bạn đang dùng AI quá nhanh. Vui lòng đợi khoảng 1 phút rồi thử lại nhé!',
            `User ${key} exceeded ${RATE_LIMIT_MAX_REQUESTS} AI requests/minute`,
            false
        );
    }

    recentTimestamps.push(now);
    userRequestTimestamps.set(key, recentTimestamps);
};

// ==========================================
// [Phần C] Hàm phụ trợ làm sạch và kiểm tra JSON AI trả về
// ==========================================
const parseSafeJson = (rawText) => {
    if (!rawText || typeof rawText !== 'string') {
        throw new AiServiceError(
            502,
            'AI trả về dữ liệu trống, vui lòng thử lại sau.',
            'Empty text when expecting JSON'
        );
    }

    // Đôi khi AI bọc JSON trong ```json ... ``` -> gỡ bỏ trước khi JSON.parse
    const cleanedText = rawText
        .replace(/^```json\s*/i, '')
        .replace(/^```\s*/i, '')
        .replace(/\s*```$/i, '')
        .trim();

    try {
        return JSON.parse(cleanedText);
    } catch (err) {
        throw new AiServiceError(
            502,
            'AI đang trả về định dạng chưa hợp lệ, vui lòng thử lại sau.',
            `Invalid JSON from Gemini: ${cleanedText.slice(0, 200)}`
        );
    }
};

// ==========================================
// [Phần D] Hàm nội bộ gửi 1 request lên 1 model cụ thể (có Timeout)
// ==========================================
const requestSingleModel = async ({ modelName, apiKey, timeoutMs, requestBody, expectJson }) => {
    // Thiết lập Timeout bằng AbortController
    // Nếu xóa đoạn này: Khi mạng lag hoặc Gemini không phản hồi, request sẽ bị treo mãi mãi
    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), timeoutMs);

    // Tách tên miền và ghép chuỗi URL để tránh lỗi format khi copy/paste
    const geminiHost = 'generativelanguage.googleapis.com';
    const endpoint = 'https://' + geminiHost + '/v1beta/models/' + modelName + ':generateContent';

    try {
        const response = await fetch(endpoint, {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': apiKey
            },
            body: JSON.stringify(requestBody),
            signal: controller.signal
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            const upstreamMsg = data?.error?.message || `HTTP ${response.status}`;

            if (response.status === 429) {
                throw new AiServiceError(
                    429,
                    'AI đang bận hoặc tạm hết lượt miễn phí, vui lòng thử lại sau ít phút.',
                    `Gemini 429 (${modelName}): ${upstreamMsg}`,
                    true // Cho phép thử sang model dự phòng
                );
            }

            if (
                response.status === 400 ||
                response.status === 401 ||
                response.status === 403 ||
                response.status === 404
            ) {
                throw new AiServiceError(
                    503,
                    'Không thể kết nối AI do cấu hình API Key hoặc Model chưa đúng.',
                    `Gemini Config/Model Error (${response.status} - ${modelName}): ${upstreamMsg}`,
                    false
                );
            }

            // Lỗi 500, 503 (High demand / quá tải phía Google) -> cho phép chuyển model dự phòng
            throw new AiServiceError(
                503,
                'AI đang bận, vui lòng thử lại sau.',
                `Gemini Error (${response.status} - ${modelName}): ${upstreamMsg}`,
                true
            );
        }

        const text = data?.candidates?.[0]?.content?.parts?.[0]?.text;

        if (!text || !text.trim()) {
            throw new AiServiceError(
                502,
                'AI không thể tạo câu trả lời cho nội dung này, vui lòng thử lại.',
                `Empty candidates from Gemini (${modelName}): ${JSON.stringify(data).slice(0, 200)}`,
                false
            );
        }

        const trimmedText = text.trim();

        if (expectJson) {
            return parseSafeJson(trimmedText);
        }

        return trimmedText;

    } catch (error) {
        if (error instanceof AiServiceError) {
            throw error;
        }

        if (error.name === 'AbortError') {
            throw new AiServiceError(
                504,
                'AI phản hồi quá chậm (hết thời gian chờ), vui lòng thử lại sau.',
                `Gemini timeout (${modelName}) after ${timeoutMs}ms`,
                true // Nếu model chính phản hồi quá lâu, thử sang model dự phòng
            );
        }

        throw new AiServiceError(
            503,
            'Không có kết nối mạng tới dịch vụ AI, vui lòng thử lại sau.',
            `Network error calling Gemini (${modelName}): ${error.message}`,
            false
        );
    } finally {
        clearTimeout(timeoutId);
    }
};

// ==========================================
// [Phần E] Hàm dùng chung gọi Gemini (Có cơ chế Fallback sang Model dự phòng)
// ==========================================
const callGemini = async ({
    userId,
    prompt,
    systemInstruction = '',
    history = [],
    expectJson = false,
    temperature = 0.7
}) => {
    // 1. Kiểm tra giới hạn số lần gọi theo user (chỉ tính 1 lần dù có chuyển model dự phòng)
    checkRateLimit(userId);

    // 2. Đọc cấu hình từ .env
    const apiKey = process.env.GEMINI_API_KEY ? process.env.GEMINI_API_KEY.trim() : '';
    const primaryModel = process.env.GEMINI_MODEL ? process.env.GEMINI_MODEL.trim() : '';
    const fallbackModel = process.env.GEMINI_FALLBACK_MODEL
        ? process.env.GEMINI_FALLBACK_MODEL.trim()
        : '';
    const timeoutMs = Number(process.env.AI_TIMEOUT_MS) || 15000;

    if (!apiKey || apiKey === 'dan_api_key_cua_ban_vao_day') {
        throw new AiServiceError(
            503,
            'Hệ thống AI chưa được cấu hình API Key. Vui lòng kiểm tra file .env ở Backend.',
            'Missing GEMINI_API_KEY in .env'
        );
    }

    if (!primaryModel) {
        throw new AiServiceError(
            503,
            'Hệ thống AI chưa được cấu hình tên model (GEMINI_MODEL).',
            'Missing GEMINI_MODEL in .env'
        );
    }

    // 3. Lắp ghép nội dung gửi lên Gemini API
    const contents = [
        ...history,
        {
            role: 'user',
            parts: [{ text: prompt }]
        }
    ];

    const requestBody = {
        contents,
        generationConfig: {
            temperature
        }
    };

    if (systemInstruction) {
        requestBody.systemInstruction = {
            parts: [{ text: systemInstruction }]
        };
    }

    if (expectJson) {
        requestBody.generationConfig.responseMimeType = 'application/json';
    }

    // 4. Gọi model chính; nếu bị quá tải (isRetryable = true) và có model dự phòng thì tự động gọi lại
    try {
        return await requestSingleModel({
            modelName: primaryModel,
            apiKey,
            timeoutMs,
            requestBody,
            expectJson
        });
    } catch (primaryError) {
        if (
            primaryError instanceof AiServiceError &&
            primaryError.isRetryable &&
            fallbackModel &&
            fallbackModel !== primaryModel
        ) {
            console.warn(
                `🔄 Model chính (${primaryModel}) đang bận, tự động chuyển sang model dự phòng (${fallbackModel})...`
            );
            return await requestSingleModel({
                modelName: fallbackModel,
                apiKey,
                timeoutMs,
                requestBody,
                expectJson
            });
        }

        throw primaryError;
    }
};

// ==========================================
// [Phần F] Lấy danh sách Model khả dụng từ Google (ListModels)
// ==========================================
const listAvailableModels = async () => {
    const apiKey = process.env.GEMINI_API_KEY ? process.env.GEMINI_API_KEY.trim() : '';
    const timeoutMs = Number(process.env.AI_TIMEOUT_MS) || 15000;

    if (!apiKey || apiKey === 'dan_api_key_cua_ban_vao_day') {
        throw new AiServiceError(
            503,
            'Hệ thống AI chưa được cấu hình API Key.',
            'Missing GEMINI_API_KEY when listing models'
        );
    }

    const controller = new AbortController();
    const timeoutId = setTimeout(() => controller.abort(), timeoutMs);

    const geminiHost = 'generativelanguage.googleapis.com';
    const endpoint = 'https://' + geminiHost + '/v1beta/models';

    try {
        const response = await fetch(endpoint, {
            method: 'GET',
            headers: {
                'x-goog-api-key': apiKey
            },
            signal: controller.signal
        });

        const data = await response.json().catch(() => ({}));

        if (!response.ok) {
            const upstreamMsg = data?.error?.message || `HTTP ${response.status}`;
            throw new AiServiceError(
                503,
                'Không thể lấy danh sách model từ Gemini.',
                `ListModels Error (${response.status}): ${upstreamMsg}`
            );
        }

        const rawModels = Array.isArray(data.models) ? data.models : [];

        return rawModels
            .filter(
                (m) =>
                    Array.isArray(m.supportedGenerationMethods) &&
                    m.supportedGenerationMethods.includes('generateContent')
            )
            .map((m) => ({
                modelId: String(m.name || '').replace(/^models\//, ''),
                displayName: m.displayName || ''
            }));
    } catch (error) {
        if (error instanceof AiServiceError) throw error;
        if (error.name === 'AbortError') {
            throw new AiServiceError(
                504,
                'Hết thời gian chờ khi lấy danh sách model.',
                `ListModels timeout after ${timeoutMs}ms`
            );
        }
        throw new AiServiceError(
            503,
            'Lỗi mạng khi lấy danh sách model từ Google.',
            `ListModels network error: ${error.message}`
        );
    } finally {
        clearTimeout(timeoutId);
    }
};

module.exports = {
    callGemini,
    listAvailableModels,
    AiServiceError
};