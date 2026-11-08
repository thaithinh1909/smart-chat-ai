// File này định nghĩa cấu trúc của một Người dùng trong ứng dụng.

class User {
  final int id;
  final String username;
  final String email;
  final String? avatarUrl; // Có dấu ? vì người dùng có thể chưa có avatar

  // Constructor
  User({
    required this.id,
    required this.username,
    required this.email,
    this.avatarUrl,
  });

  // Hàm chuyển đổi từ chuỗi JSON (Backend trả về) thành Đối tượng User (Flutter hiểu được)
  // factory giống như một "nhà máy" sản xuất ra User từ một Map JSON.
  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      username: json['username'],
      email: json['email'],
      avatarUrl: json['avatar_url'],
    );
  }
}