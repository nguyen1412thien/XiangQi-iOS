# Luật Design & Theme — XiangQi-iOS

Tài liệu này quy định cách khai báo và đồng bộ màu sắc giao diện theo chủ đề (`VisualTheme`) để đảm bảo mọi màn hình, nút bấm, chữ nhấn và nền ứng dụng luôn thống nhất ở cả Light Mode và Dark Mode.

---

## Quy tắc 1 — Single Source of Truth

- Mọi token màu giao diện theo chủ đề **phải** được định nghĩa tập trung trong `VisualTheme` tại [BoardAppearance.swift](file:///Users/nguyenthien1412/Documents/ChineseChess/XiangQi-iOS/XiangQi-iOS/Shared/Theme/BoardAppearance.swift).
- Tất cả các `switch` trên `VisualTheme` **không được dùng `default:`**, để trình biên dịch Swift tự động báo lỗi và ép cập nhật đầy đủ mỗi khi thêm một case chủ đề mới.

---

## Quy tắc 2 — Checklist bắt buộc khi thêm `VisualTheme` mới

Khi thêm một chủ đề mới vào `enum VisualTheme`, phải khai báo đầy đủ các thành phần sau:

1. `title`: Tên tiếng Việt hiển thị trong `SettingsSheet`.
2. `backdropColors(for:)`: Gradient nền 2 màu riêng biệt cho cả Light Mode và Dark Mode, áp dụng xuyên suốt cả Màn hình chính (`mainMenu`) và Màn hình trận đấu (`gameScreen`) thông qua `ThemeBackdropView`.
3. `accentColor(for:)`: Màu nhấn tối ưu độ tương phản riêng cho Light Mode và Dark Mode, dùng cho:
   - Chữ nhấn, icon chế độ (`AI`, `2P`, `PvP`), nút `Cài đặt` ở menu chính.
   - Nút `Đầu hàng`, viền nhấn thanh trạng thái, và lưới nền `Canvas`.
   - Hệ thống `.tint(accent)` cho các nút `.buttonStyle(.glassProminent)`, `Toggle`, `Picker`, `Link`, và nút hành động chính trong các sheet.
4. `sealBackground`: Màu nền con dấu `象` tại Màn hình chính.
5. `backdropImage` *(tùy chọn)*: Ảnh texture bổ trợ trong `ThemeBackdropView` khi vào trận đấu (`showTexture: true`).
6. Palette bàn cờ, quân cờ (`XiangqiBoardScene+BoardSurface.swift`, `+PieceRendering.swift`, `+Hints.swift`) và bộ âm thanh tương ứng nếu có.

---

## Quy tắc 3 — Không hardcode màu chủ đạo trong View

- **Cấm** hardcode màu nhấn hoặc màu nền chủ đạo cố định trong `MatchView`, `SettingsSheet` hoặc bất kỳ sheet/component nào thuộc `Features/`.
- Luôn đọc màu nhấn từ `vm.visualTheme.accentColor(for: colorScheme)` và nền từ `ThemeBackdropView(theme: vm.visualTheme, showTexture: ...)`.
- Mọi `.sheet(...)` trình bày từ `MatchView` phải được gắn `.tint(accent)` trực tiếp trên nội dung sheet để đảm bảo các control hệ thống bên trong modal luôn đồng bộ màu theo chủ đề hiện tại.
