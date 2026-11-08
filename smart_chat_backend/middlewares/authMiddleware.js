// File này là "Bảo vệ", dùng để kiểm tra thẻ JWT trước khi cho phép vào các API nhạy cảm.

const jwt = require('jsonwebtoken');

const verifyToken = (req, res, next) => {
    // 1. Lấy token từ header của request (Flutter sẽ gửi kèm token ở đây)
    // Định dạng gửi lên thường là: "Bearer <chuỗi_token>"
    const authHeader = req.headers.authorization;
    
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
        return res.status(401).json({ message: 'Không tìm thấy Token, từ chối truy cập!' });
    }

    // 2. Cắt bỏ chữ "Bearer " để lấy đúng chuỗi token
    const token = authHeader.split(' ')[1];

    try {
        // 3. Giải mã token bằng chìa khóa bí mật
        // Nếu token đúng, nó sẽ trả ra cục data mình đã gói lúc đăng nhập (có chứa userId)
        const decoded = jwt.verify(token, process.env.JWT_SECRET);
        
        // 4. Gắn thông tin giải mã được vào request để các Controller phía sau dùng
        req.user = decoded; 
        
        // 5. next() cho phép request đi tiếp vào Controller
        next();
    } catch (error) {
        // Nếu token sai, bị sửa đổi, hoặc hết hạn
        return res.status(403).json({ message: 'Token không hợp lệ hoặc đã hết hạn!' });
    }
};

module.exports = verifyToken;