# LắcKy — Nền Tảng Trao Tặng & Chia Sẻ Đồ Dùng Cũ Tích Hợp AI

## 📖 Giới thiệu chung
**LắcKy** là ứng dụng di động phi lợi nhuận giúp kết nối cộng đồng trao tặng và tái sử dụng đồ dùng cũ, tích hợp **Trí tuệ Nhân tạo (Google Gemini AI)** để tự động nhận diện đồ vật qua ảnh chụp, đánh giá tình trạng và ước tính giá trị tiết kiệm cho người nhận. Hệ thống bao gồm ứng dụng di động (**Flutter**), máy chủ API (**Node.js / Express + Socket.IO**), cơ sở dữ liệu (**MySQL**) và cổng quản trị web (**React + Vite**).

## 🚀 Các tính năng nổi bật
* **🤖 Đăng đồ thông minh bằng AI:** Chụp hoặc chọn ảnh món đồ, AI tự động gợi ý tên sản phẩm, danh mục (7 nhóm chuẩn), mô tả chi tiết, tình trạng độ mới và giá trị ước tính.
* **🔍 Tìm kiếm & Gợi ý theo khu vực:** Lọc bài đăng theo danh mục, bộ lọc **Cùng khu vực**, tìm kiếm bằng từ khóa hoặc hình ảnh AI.
* **🤝 Quy trình Trao tặng & Hẹn lịch nhận đồ:** Yêu cầu nhận đồ, xác nhận lịch hẹn, theo dõi trạng thái giao dịch minh bạch và lưu lại lịch sử/giá trị đã tiết kiệm.
* **💬 Nhắn tin Thời gian thực (Real-time Chat):** Trao đổi trực tiếp giữa người tặng và người nhận qua Socket.IO (hỗ trợ gửi ảnh, trạng thái đã xem).
* **🔔 Hệ thống Thông báo:** Thông báo tức thì cho tin nhắn mới, tiến độ giao dịch, nhắc lịch hẹn và thông báo từ Ban Quản Trị.
* **🛡️ Cổng Quản Trị Hệ Thống (Admin Web):** Quản lý người dùng & quản trị viên, kiểm duyệt bài đăng, theo dõi giao dịch, xử lý báo cáo vi phạm (kèm ảnh bằng chứng), hộp thư góp ý, phát thông báo & xem lịch sử gửi, nhật ký hoạt động (Audit Logs).

## 🛠 Công nghệ sử dụng
* **Mobile App:** Flutter / Dart
* **Admin Web:** React, Vite, Tailwind CSS
* **Backend (API Server):** Node.js, Express.js, Socket.IO
* **Trí tuệ nhân tạo:** Google Gemini AI (`@google/generative-ai`)
* **Cơ sở dữ liệu:** MySQL
* **Lưu trữ ảnh & Bảo mật:** Cloudinary, JSON Web Tokens (JWT)

## ⚙️ Hướng dẫn cài đặt & Chạy thử

**1. Khởi chạy Backend Server:**
```bash
cd backend
npm install
npm start
```

**2. Khởi chạy Admin Web:**
```bash
cd admin-web
npm install
npm run dev
```

**3. Khởi chạy Mobile App (Flutter):**
```bash
flutter pub get
flutter run
```
