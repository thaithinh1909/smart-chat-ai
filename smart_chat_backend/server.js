// File khởi chạy Backend (Kết hợp Express REST API, Thư mục ảnh tĩnh và Socket.IO Realtime)

const express = require('express');
const http = require('http');
const path = require('path'); // Module xử lý đường dẫn thư mục
const { Server } = require('socket.io');
const cors = require('cors');
require('dotenv').config();
require('./config/db.js');

const authRoutes = require('./routes/authRoutes.js'); 
const userRoutes = require('./routes/userRoutes.js'); 
const chatRoutes = require('./routes/chatRoutes.js');
const aiRoutes = require('./routes/aiRoutes.js'); // THÊM DÒNG NÀY
const { setupChatSocket } = require('./sockets/chatSocket.js');

const app = express();
const server = http.createServer(app);

const io = new Server(server, {
    cors: {
        origin: '*',
        methods: ['GET', 'POST']
    }
});

app.set('io', io);
setupChatSocket(io);

app.use(cors());
app.use(express.json());

// Mở công khai thư mục 'uploads' để trình duyệt và Flutter tải được hình ảnh
app.use('/uploads', express.static(path.join(__dirname, 'uploads')));

app.use('/api/auth', authRoutes);
app.use('/api/users', userRoutes); 
app.use('/api/chat', chatRoutes);
app.use('/api/ai', aiRoutes);

app.get('/', (req, res) => {
    res.json({ message: "SMART CHAT API & SOCKET.IO IS RUNNING!" });
});

const PORT = process.env.PORT || 5000;
server.listen(PORT, () => {
    console.log(`🚀 Server & Socket.IO đang chạy tại: http://localhost:${PORT}`);
});