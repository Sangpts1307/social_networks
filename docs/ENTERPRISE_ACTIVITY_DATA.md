# Dữ liệu hoạt động doanh nghiệp cho môi trường local

Bộ dữ liệu này là **dữ liệu giả lập có quan hệ nghiệp vụ**, không phải hồ sơ nhân sự hoặc hội thoại của một doanh nghiệp thật. Chỉ chạy trong môi trường demo/local. Các bản ghi mới dùng ID cố định và seeder có thể chạy lại mà không nhân đôi.

Chạy các seeder nền (`OrganizationSeeder`, `RbacSeeder`, `EnterprisePositionsSeeder`, `SocialDemoSeeder`) trước khi chạy bộ mở rộng. Không chạy lại `EnterprisePositionsSeeder` trên tài khoản đang sử dụng vì seeder nền cập nhật mật khẩu của các tài khoản mẫu.

```bash
PHP84='/Users/sangpt/Library/Application Support/Herd/bin/php84'
cd services/identity-service && "$PHP84" artisan db:seed --class=EnterpriseActivityPeopleSeeder --force
cd ../social-service && "$PHP84" artisan db:seed --class=EnterpriseActivitySeeder --force
cd ../chat-service && "$PHP84" artisan db:seed --class=EnterpriseActivityChatSeeder --force
cd ../notification-service && "$PHP84" artisan db:seed --class=EnterpriseActivityNotificationSeeder --force
```

Kết quả trên máy local ngày 17/12/2026: 105 tài khoản, 20 đơn vị, 167 bài viết, 294 bình luận, 598 lượt thích, 31 hội thoại, 152 tin nhắn, 134 thông báo. Các tài khoản thêm mới có mật khẩu ngẫu nhiên không được công bố; dùng tài khoản demo hiện có để xem dữ liệu. Tin nhắn và bài viết mới là nội dung mẫu, không có tệp đính kèm giả.

Seeder này chỉ tăng mật độ dữ liệu ở backend. Các màn web còn nhập `mock/store` hoặc `mock/mockData.js` vẫn chưa đọc dữ liệu này qua Gateway; cần nối API và kiểm thử từng màn để demo hiển thị đồng nhất.
