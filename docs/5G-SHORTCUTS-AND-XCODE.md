# 5G Shortcuts Flow & Xcode Setup Guide

Tài liệu tóm tắt các thay đổi bổ sung cho **GPSChanger** để hỗ trợ:
1. Tự động hóa luồng kết nối / Teleport trên mạng **5G (không có Wi-Fi)** bằng **iOS Shortcuts (`x-callback-url`)**.
2. Build, ký và chạy trực tiếp từ **Xcode** (kèm script ghép nối USB 1 lần `Pair-After-Xcode.sh`).

---

## 1. Kiến trúc luồng 5G 1 chạm (Shortcuts Round-Trip)

Do iOS không cho phép ứng dụng bên thứ ba tự bật/tắt Wi-Fi hoặc Chế độ máy bay (Airplane Mode), và trên mạng 5G đơn thuần iOS chỉ cho phép mở tunnel `RPPairing` mới tới `10.7.0.1` khi đang ở Chế độ máy bay, luồng tự động sử dụng **2-chiều `x-callback-url`** giữa `GPSChanger` và ứng dụng **Phím tắt (Shortcuts)**:

```text
[GPSChanger]
   │  Bấm nút 5G (Teleport 5G hoặc 5G Reconnect)
   ▼
shortcuts://x-callback-url/run-shortcut?name=GPS5G_On&x-success=gpschanger://5g-ready
   │  Shortcuts tắt Wi-Fi + bật Chế độ máy bay
   ▼
[GPSChanger] (.onOpenURL -> "5g-ready")
   │  Đợi 0.5s ổn định radio -> gọi teleport(to:) hoặc runSetup()
   │  (Nếu cần tải Developer Image 18 MB lần đầu -> waitForInternet kích hoạt GPS5G_Off sớm)
   ▼
shortcuts://x-callback-url/run-shortcut?name=GPS5G_Off&x-success=gpschanger://5g-done
   │  Shortcuts tắt Chế độ máy bay -> 5G hoạt động lại bình thường
   ▼
[GPSChanger] (.onOpenURL -> "5g-done")
   └─ Kết thúc flow, giữ nguyên kết nối giả lập GPS trên 5G
```

### Các file đã chỉnh sửa / bổ sung
| File | Vai trò |
|---|---|
| `project.yml` | Đăng ký `CFBundleURLTypes` (`gpschanger://`), `LSApplicationQueriesSchemes` (`shortcuts`) và cấu hình mặc định `LOOPBACK_PROFILE_URL`. |
| `App/GPSChangerApp.swift` | Bắt URL callback qua `.onOpenURL` và chuyển cho `LocationSession.handleIncomingURL(_:)`. |
| `App/Session/LocationSession.swift` | Thêm state machine `start5GFlow(target:)`, `handleIncomingURL(_:)`, `continue5GFlowAfterAirplaneOn()`, `openShortcut(_:callbackHost:)`, và tự kích hoạt `GPS5G_Off` trong `waitForInternet(_:)` nếu cần tải DDI. |
| `App/Views/HomeView.swift` | Thêm nút **5G** trong `selectionPanel` (chọn điểm rồi Teleport qua 5G), nút **5G Reconnect** trên toolbar, và `.onChange(of: session.completed5GTarget)` để cập nhật Recents & tâm bản đồ. |
| `Pair-After-Xcode.sh` | Script chạy 1 lần trên macOS sau khi cài app từ Xcode để tạo `rppairing.plist` (hostname `gpschanger`) và chép vào `/Documents/rppairing.plist` của app. |

---

## 2. Thiết lập 2 Phím tắt trên iPhone (1 lần)

Mở ứng dụng **Phím tắt (Shortcuts)** trên iPhone và tạo đúng 2 phím tắt:

1. **`GPS5G_On`**
   - **Đặt Wi-Fi** (*Set Wi-Fi*) → **Tắt** (*Turn Off*)
   - **Đặt Chế độ máy bay** (*Set Airplane Mode*) → **Bật** (*Turn On*)
2. **`GPS5G_Off`**
   - **Đặt Chế độ máy bay** (*Set Airplane Mode*) → **Tắt** (*Turn Off*)

> Lần chạy đầu tiên, iOS sẽ hỏi quyền cho phép `GPSChanger` mở `Phím tắt` — chọn **Luôn cho phép**.

---

## 3. Cài đặt & chạy từ Xcode trên macOS

1. Tải `IDevice.xcframework` vào `Frameworks/` và sinh project bằng `xcodegen generate`.
2. Mở `GPSChanger.xcodeproj` trong Xcode:
   - Chọn target **GPSChanger** → **Signing & Capabilities** → chọn Apple ID làm **Team** và đổi **Bundle Identifier** sang định dạng riêng có chứa chữ `gpschanger` (ví dụ `com.tenban.gpschanger`).
3. Cắm iPhone (đã bật Developer Mode), chọn thiết bị và bấm **Run (`⌘R`)**.
4. Chạy ghép nối 1 lần duy nhất qua USB:
   ```bash
   ./Pair-After-Xcode.sh
   ```
5. Trên iPhone, cài **LocalDevVPN** hoặc **Clash Mi** (dùng `Kit/loopback.yaml`), bật VPN rồi mở **GPSChanger** bấm **Kiểm tra ngay**.
