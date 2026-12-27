# Remote Unlock (HarmonyOS 7 -> Windows)

Ứng dụng **Remote Unlock** viết bằng **ArkTS / ArkUI** cho HarmonyOS NEXT / 7, cho phép mở khóa, khóa màn hình và tắt máy tính Windows từ xa bằng **Khuôn mặt 3D (ATL4)** và **Vân tay**, kết nối trực tiếp với [`czqu/RemoteFingerUnlock`](https://github.com/czqu/RemoteFingerUnlock) qua Wi-Fi, Tailscale/MeshArc hoặc Bluetooth.

## Tính năng chính
- **Xác thực thông minh:** Tự động kiểm tra phần cứng **Face 3D (`ATL4`)** — nếu có sẽ quét khuôn mặt trước (thất bại hiện chọn **1. Quét vân tay** / **2. Kết thúc**); nếu không có Face 3D sẽ quét thẳng bằng vân tay. Hỗ trợ tự động mở khóa khi vừa mở app.
- **Cử chỉ toàn màn hình:**
  - **Vuốt lên:** Mở khóa Windows (hỗ trợ chờ máy tính khởi động trong **10 giây** chạy ngầm, kèm nút `✕` hủy lệnh).
  - **Vuốt xuống:** Tắt máy Windows (**Shutdown**, đếm ngược an toàn **5 giây** kèm nút `✕` hủy).
  - **Nút `Khóa`:** Khóa màn hình Windows ngay lập tức.
- **Quản lý nhiều PC & Tài khoản:** Lưu danh sách PC (quét Wi-Fi LAN cổng `2091`, quét Bluetooth đã ghép nối, hoặc nhập IP thủ công) và thêm nhiều tài khoản Windows qua nút `⋮`.
- **Giao diện & Ngôn ngữ:** 5 nền có sẵn (*Sáng, Đen tối, Đại dương, Cực quang, Hoàng hôn*) + chọn **ảnh từ Thư viện máy**, kèm **3 ngôn ngữ** (*Tiếng Việt, English, 中文*).
- **Mở nhanh MeshArc:** Nút `MeshArc` trên thanh tiêu đề để chuyển nhanh sang bật VPN Tailscale.

## Cấu trúc thư mục
- `harmonyos-client/Index.ets`: Toàn bộ mã nguồn giao diện & logic ArkTS.
- `harmonyos-client/module.json5`: Khai báo `EntryAbility` và các quyền (`ACCESS_BIOMETRIC`, `INTERNET`, `GET_WIFI_INFO`, `ACCESS_BLUETOOTH`).
- `app_icon.png`: Logo ứng dụng (`512x512`).
- `windows-companion/server.py`: Server Python mẫu (tùy chọn) để test kết nối HTTP cục bộ.

## Hướng dẫn build trên DevEco Studio
1. Tạo project **Empty Ability (ArkTS)** trong **DevEco Studio**.
2. Chép `harmonyos-client/Index.ets` vào `entry/src/main/ets/pages/Index.ets`.
3. Chép `harmonyos-client/module.json5` vào `entry/src/main/module.json5`.
4. Chép `app_icon.png` vào `AppScope/resources/base/media/app_icon.png` và `entry/src/main/resources/base/media/app_icon.png`, sau đó cập nhật `"icon": "$media:app_icon"` trong `AppScope/app.json5` và tên app `"Remote Unlock"` trong `string.json`.
5. Bật **Automatically generate signature** trong `File -> Project Structure -> Signing Configs` và bấm **Run** lên thiết bị HarmonyOS.
