# DuoPad

Tweak Rootless (`iphoneos-arm64`) mang phong cách **iPhone Duo** lên **iPad Gen 9 (10.2 inch, tỷ lệ 4:3, không tai thỏ)** chạy **iPadOS 18.6.2**.

## Tính năng chính

1. **Cụm Đồng hồ, Pin & Mạng kiểu DuoBar (`DuoCornerStatusView` + `DuoBatteryNetworkRing`)**
   - Ẩn cụm trạng thái mặc định của iPadOS 18 (`STUIStatusBar` / `_UIStatusBar` / `UIStatusBar_Modern`) và hiển thị cụm tối giản ở góc trên bên phải (`top: safeAreaInsets.top + 6pt`, `right: 20pt`).
   - Đồng hồ số SF Pro Rounded Semibold `15pt` có bóng đổ nhẹ (`shadowRadius: 3`).
   - Vòng tròn Pin kiêm Mạng `44x44pt` với nền kính mờ `36x36pt`, vòng cung `CAShapeLayer` (`lineWidth: 3.5pt`, `kCALineCapRound`) co giãn mượt theo mức pin, đổi màu động (Trắng sáng / Xanh ngọc phát sáng khi sạc `#30D158` / Vàng Low Power `#FFD60A` / Đỏ `< 20%` `#FF453A`).
   - Theo dõi kết nối trực tiếp bằng `NWPathMonitor` (`Network.framework`) để hiển thị SF Symbols (`wifi`, `cellularbars`, `airplane`, `wifi.slash`).
   - Chạm vào vòng tròn mở thẻ kính mờ hiển thị % pin chi tiết, tên Wi-Fi, công tắc Low Power Mode và nút Respring.
   - Khi mở ứng dụng toàn màn hình, tự thu gọn sát góc phải trên (tránh nút `...` đa nhiệm ở giữa cạnh trên iPadOS 18) hoặc ẩn hoàn toàn ở chế độ Chỉ màn hình chính.

2. **Thanh Dock dọc Liquid Glass & Nút Spotlight tách rời (`DuoVerticalDock` & `DuoSearchButton`)**
   - Biến đổi `SBDockView` / `SBFloatingDockView` thành con nhộng dọc (`width: 68pt`, `cornerRadius: 34pt`, `right: 18pt`, hỗ trợ đổi Trái/Phải) dùng `UIVisualEffectView` + viền phản sáng `CAGradientLayer` `1pt`, chứa 4–5 icon.
   - Nút Spotlight tròn `46x46pt` tách rời bên dưới Dock (`right: 29pt`, `bottom: 24pt`), đồng bộ nền kính và mở Spotlight qua `SBIconController`.

3. **Bố cục màn hình chính thẳng cột (Portrait 3:4 & Landscape 4:3)**
   - **Portrait (3:4):** Lưới 6 cột thẳng hàng tuyệt đối, chừa lề phải `96pt` tránh Dock. Hàng 1–2 gồm Widget 1 (cột 1–2), Widget 2 (cột 3–4), cụm 2x2 icon (cột 5–6 thẳng tắp với cột 5–6 bên dưới).
   - **Landscape (4:3):** Chế độ Dual-Page Split chia 2 nửa trái/phải cách nhau `32pt` (nửa trái: 2 Widget trên + lưới 4x4; nửa phải: lưới 4x5 ngang đỉnh Widget trái).

## Biên dịch với Theos

```bash
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
```
