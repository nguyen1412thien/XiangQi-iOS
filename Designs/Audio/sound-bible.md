# Quy chuẩn âm thanh XiangQi iOS

**Trạng thái:** Ghi nhận hành vi runtime và quy ước cho các lần sửa sau
**Phạm vi:** Hiệu ứng trong ván, tiếng báo chiếu và rung trên các chủ đề
**Cập nhật:** 2026-12-05

Tài liệu này ghi lại hành vi âm thanh hiện tại và đặt quy tắc cho các thay đổi
sau này. Nội dung dựa trên asset được đóng gói và code runtime, không chỉ dựa
trên các bản nghe thử.

## Bản sắc âm thanh

- Giữ cảm giác bàn cờ chân thực, điềm tĩnh và rõ ràng. Âm thanh làm nổi bật
  chọn quân, đi quân, ăn quân, chiếu tướng và kết quả ván; không lấn át thao tác.
- Hiệu ứng cần có tiếng chạm rõ ngay đầu và đuôi âm tự nhiên, ngắn; vẫn phải
  nhận ra được trên loa điện thoại.
- Mỗi chủ đề có bảng âm riêng. Không dùng bản preview làm asset runtime nếu
  chưa xác nhận nó có trong gói ứng dụng.
- Game hiện không có nhạc nền hoặc âm thanh môi trường. Tiếng báo chiếu là cue
  riêng, có thể bật/tắt qua tùy chọn âm thanh.
- Người chơi vẫn phải hiểu được trạng thái bàn cờ khi tắt tiếng và rung. Thông
  tin quan trọng phải được thể hiện trực quan trên bàn.

## Định hướng theo chủ đề

| Chủ đề | Định hướng |
| --- | --- |
| **Cổ điển (`classic`)** | Tiếng gỗ ấm, khô; nhạc thắng/thua tiết chế như thanh gỗ. |
| **Đền Đá Cổ (`pixel`)** | Va chạm đá/gốm sáng, đuôi sạn ngắn; kết quả có sắc thái chuông nhưng không phô trương. |
| **Bản Đồ Cổ (`paper-map`)** | Tiếng giấy da và quân cờ nhẹ; kết quả như tiếng dây gảy ngắn. |
| **Hầm Ngục Tối (`nulltale`)** | Âm synth/chiptune gọn, tắt nhanh và cao độ rõ. |
| **Vân Gỗ (`wood-grain`)** | Tiếng gỗ tự nhiên, ấm. Chọn quân nhẹ; đi quân chạm bàn chắc và rõ; hủy chọn thì nhỏ hơn. Tránh tiếng lạch cạch quá mức hoặc đuôi va chạm dài. Đây là định hướng làm việc dựa trên chủ đề và thao tác hiện tại; chưa có tài liệu thiết kế âm thanh riêng cho Vân Gỗ. |

Prompt và ghi chú nguồn của các chủ đề hiện có nằm trong
[audio-prompts.md](audio-prompts.md). Asset runtime nằm ở
[Resources/Audio](../../XiangQi-iOS/Resources/Audio/). Tài liệu preview ở
`Previews/` có thể mô tả những bản âm cũ không được đóng gói trong app.

## Quy ước sự kiện và thời điểm phát

| Sự kiện | Hành vi runtime | Âm lượng / rung |
| --- | --- | --- |
| Chọn quân | Phát cue `select` của chủ đề khi quân được chọn. | Rung nhẹ. |
| Hủy chọn, không chọn quân khác | Phát cue `move` của chủ đề ở mức nhỏ. | 35% âm lượng SFX thường; không rung. |
| Chuyển thẳng sang chọn quân khác | Không phát cue hạ quân nhẹ; quân mới vẫn có cue `select`. | Không rung khi hủy. |
| Đi quân | Phát cue `move` ngay lúc quân chạm bàn, không đợi animation hạ hoàn tất. | Rung vừa; nước chiếu dùng mức âm riêng cho va chạm. |
| Ăn quân | Phát cue `capture` tại điểm chạm. Vân Gỗ dùng `capture_check` nếu nước ăn đồng thời chiếu. | Rung mạnh. |
| Chiếu tướng | Phát giọng báo chiếu đã chọn cùng thời điểm chạm của nước đi/ăn quân. | Rung cảnh báo. |
| Bắt đầu ván | Phát cue `start` của chủ đề; cue bắt đầu mới dừng các hiệu ứng đang phát. | Không rung. |
| Kết quả ván | Phát `win` hoặc `loss`; Vân Gỗ có thêm cue `draw`. | Thắng rung báo thành công; thua và hòa hiện dùng rung báo lỗi. |
| Nước đi không hợp lệ | Vân Gỗ có thể phát cue `invalid`; các chủ đề khác hiện im lặng. | Không rung. |
| Đổi lựa chọn trong UI | Dùng rung chọn hệ thống cho picker/segmented control tương ứng. | Không phát SFX trong ván. |

**Quy tắc chạm bàn:** sự kiện chạm bàn trên hình ảnh là mốc gọi âm thanh.
Animation có thể tiếp tục lắng xuống sau khi tiếng đã phát. Không chuyển tiếng
đi/ăn quân sang cuối animation chỉ để đồng bộ callback với lúc animation kết
thúc.

**Quy tắc hủy chọn:** chỉ phát tiếng đi quân nhỏ nếu thao tác kết thúc mà không
có quân nào được chọn. Nếu người chơi chọn quân khác ngay trong thao tác đó,
bỏ tiếng hạ nhẹ để tránh hai tiếng quân chồng lên nhau.

## Mức âm và asset

- Mức SFX thường là `1.0`; tiếng hạ nhẹ khi hủy chọn là `0.35`; hiệu ứng va
  chạm của nước chiếu/ăn chiếu được nhân với `0.85`.
- Đây là hệ số phát tương đối, không phải chuẩn loudness đo được. Asset cần
  sạch, không clipping; cần nghe đối chiếu giữa các chủ đề trên loa điện thoại.
- Mốc thời lượng trong prompt hiện có: chọn quân 40–90 ms, đi quân 70–140 ms,
  ăn quân 110–220 ms, thắng/thua 350–650 ms. Đây là mục tiêu thiết kế, không
  có nghĩa mọi asset runtime hiện tại đều đạt mốc này.
- Các chủ đề runtime đều có `select`, `move`, `capture`, `start`, `win`, `loss`.
  Vân Gỗ còn có `capture_check`, `draw`, `invalid`. Giọng báo chiếu gồm
  `check_zh_cn` và `check_zh_cn_alt`.
- Vân Gỗ chưa có danh mục/preview âm thanh riêng. Bổ sung nguồn, giấy phép,
  định dạng và thời lượng khi đã xác minh; không suy luận xuất xứ từ tên file.

## Phát âm thanh và khả năng tiếp cận

- Phát cue gameplay qua `SoundManager`; không gọi âm thanh trực tiếp từ View
  hoặc node của bàn cờ.
- Clip đóng gói được giải mã ở dạng PCM mono 44,1 kHz. Giữ tên sự kiện theo
  dạng `<theme>_<event>.wav` mà runtime đang dùng.
- Runtime tách player node cho chọn quân, bắt đầu ván và giọng báo chiếu; các
  hiệu ứng còn lại dùng pool để tiếng nước đi/ăn quân liên tiếp không làm mất
  tiếng trước.
- App dùng audio session kiểu ambient và trộn với âm thanh ứng dụng khác. Tắt
  âm thanh sẽ dừng playback; tùy chọn rung hoạt động độc lập.
- Có thể chọn giọng báo chiếu trong Cài đặt. Cả hai giọng dùng cùng mốc sự kiện
  và không thay thế dấu hiệu chiếu trực quan trên bàn.
- Rung là tùy chọn. Không để âm thanh hoặc rung là tín hiệu duy nhất cho nước
  đi hợp lệ, ăn quân, chiếu tướng hay kết quả ván.

## Khoảng trống cần xử lý

1. `audio-prompts.md` mới bao quát bốn chủ đề và có trước bộ asset
   Vân Gỗ. Bổ sung nguồn asset Vân Gỗ và prompt đã được duyệt sau khi xác minh.
2. README preview của Pixel ghi rõ một số bản nghe thử cũ khác với asset runtime.
   Giữ sự phân biệt đó khi cập nhật danh mục.
3. Hiện chỉ Vân Gỗ có cue hòa. Các chủ đề khác dùng cue thua khi hòa; cần thêm
   asset và hành vi riêng trước khi xem âm thanh hòa là nhất quán. Rung hòa hiện
   cũng dùng rung báo lỗi; cần quyết định có đổi sang rung trung tính không.
4. Ghi chú thiết kế và phần ghi công trong app mô tả nguồn giọng báo chiếu
   không thống nhất. Đối chiếu nguồn và giấy phép trước khi thay đổi hoặc phân
   phối lại các file đó. Giữ ghi công chi tiết trong app và tài liệu asset.

## Tham chiếu triển khai

- [SoundManager.swift](../../XiangQi-iOS/Shared/Audio/SoundManager.swift) —
  định tuyến playback, mức âm tương đối, rung và audio session.
- [XiangqiBoardScene.swift](../../XiangQi-iOS/Features/Match/Board/XiangqiBoardScene.swift) —
  trigger chọn/hạ/hủy chọn và sự kiện chạm bàn.
- [GameViewModel.swift](../../XiangQi-iOS/Features/Match/GameViewModel.swift) —
  chọn sự kiện đi/ăn quân, chiếu tướng và kết quả ván.
- [SettingsSheet.swift](../../XiangQi-iOS/Features/Settings/SettingsSheet.swift) —
  tùy chọn âm thanh, rung và giọng báo chiếu.
