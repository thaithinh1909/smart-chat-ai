// File này dùng để thiết lập kết nối từ Node.js đến MySQL.

const mysql = require('mysql2/promise');
require('dotenv').config();

// Tạo một "Hồ chứa kết nối" (Connection Pool)
const pool = mysql.createPool({
    host: process.env.DB_HOST,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    database: process.env.DB_NAME,
    port: process.env.DB_PORT, // Thêm dòng này để trỏ tới cổng 3307
    waitForConnections: true,
    connectionLimit: 10,
    queueLimit: 0
});

// Hàm tự chạy để kiểm tra kết nối
(async () => {
    try {
        const connection = await pool.getConnection();
        console.log('✅ Kết nối MySQL (smart_chat_db) thành công trên cổng ' + process.env.DB_PORT + '!');
        connection.release();
    } catch (error) {
        console.error('❌ Lỗi kết nối MySQL:', error.message);
    }
})();

module.exports = pool;