const express = require('express');
const cors = require('cors');
require('dotenv').config();
require('./config/db.js');

// THÊM DÒNG NÀY: Import file authRoutes
const authRoutes = require('./routes/authRoutes.js'); 
// THÊM DÒNG NÀY: Import userRoutes
const userRoutes = require('./routes/userRoutes.js');
const chatRoutes = require('./routes/chatRoutes.js');

const app = express();
app.use(cors());
app.use(express.json());

// THÊM DÒNG NÀY: Gắn đường dẫn gốc cho các route xác thực
app.use('/api/auth', authRoutes);
// THÊM DÒNG NÀY: Gắn đường dẫn /api/users
app.use('/api/users', userRoutes);
// THÊM DÒNG NÀY: Gắn đường dẫn /api/chat
app.use('/api/chat', chatRoutes);

app.get('/', (req, res) => {
    res.json({ message: "SMART CHAT API IS RUNNING!" });
});

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
    console.log(`🚀 Server đang chạy tại: http://localhost:${PORT}`);
});