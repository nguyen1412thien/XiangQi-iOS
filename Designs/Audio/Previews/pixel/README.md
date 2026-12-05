# Đền Đá Cổ (Pixel)

Các WAV trong thư mục preview này là bản thử nghiệm cũ, không phải các tệp được đóng gói trong app. Audio hiện dùng nằm ở `XiangQi-iOS/Resources/Audio/`.

## Audio hiện dùng trong app

| Sự kiện | Tệp | Thời lượng | Nguồn |
| --- | --- | ---: | --- |
| Mở màn | `pixel_start.wav` | 1,55 giây | [Doom Bell — Ev-Dawg](https://freesound.org/people/Ev-Dawg/sounds/335991/), CC BY-NC 3.0 |
| Chọn quân | `pixel_select.wav` | 0,100 giây | [Patting stone wall — vestibule-door](https://freesound.org/people/vestibule-door/sounds/669723/), CC0 |
| Hạ quân | `pixel_move.wav` | 0,071 giây | [Clicking Large Stones Together 1 — F.M.Audio](https://freesound.org/people/F.M.Audio/sounds/570526/), CC BY 4.0 |
| Ăn quân | `pixel_capture.wav` | 0,350 giây | [Stone Hit — CamoMano](https://freesound.org/people/CamoMano/sounds/431019/), CC0 |
| Thắng | `pixel_win.wav` | 2,138 giây | [Perfect Gong — qubodup](https://freesound.org/people/qubodup/sounds/160513/), CC BY 4.0 |
| Thua | `pixel_loss.wav` | 1,995 giây | [Vibraphone Sting — nomiqbomi](https://freesound.org/people/nomiqbomi/sounds/578406/), CC0 |
| Chiếu tướng | `check_zh_cn.wav` | 0,535 giây | Nguồn runtime chưa được xác minh: ghi chú cũ nêu Yue Tan; phần ghi công trong app nêu tài nguyên Tencent QQ. |

Các mẫu đã được cắt/xử lý và xuất WAV PCM mono 44,1 kHz. Phần ghi công trong
app và ghi chú lịch sử ở tài liệu này đang mâu thuẫn về nguồn giọng runtime;
xem [audio-prompts.md](../../audio-prompts.md) trước khi xác nhận nguồn hoặc
giấy phép.

## Preview thử nghiệm cũ (không đóng gói trong app)

| Tệp | Thời lượng | Nội dung |
| --- | ---: | --- |
| `pixel_select.wav` | 65 ms | Một tiếng chạm nhẹ vào đá đẽo, pha chút âm sắc retro. |
| `pixel_move.wav` | 113 ms | Quân đá chạm nền đá vôi, tiếng bật sáng với đuôi lạo xạo ngắn. |
| `pixel_capture.wav` | 171 ms | Cú va sắc như gốm, tiếp theo là cú chạm trầm và nặng hơn sau 26 ms. |
| `pixel_win.wav` | 548 ms | Ba nốt chuông đá Đô–Mi–Sol đi lên, pha nhẹ âm sắc game 16-bit. |
| `pixel_loss.wav` | 461 ms | Hai nốt đá Si–Mi đi xuống, với đuôi vang rỗng ngắn. |
| `check_zh_cn.wav` | 1.300 ms | Giọng Phổ thông của Yue Tan đọc “将军” (jiāngjūn). |

Năm hiệu ứng `pixel_*.wav` được tổng hợp cho bản mẫu, không dùng mẫu thu âm bên ngoài. Cả sáu tệp đã được kiểm tra ở định dạng WAV PCM mono, 44,1 kHz, 16-bit và có mức đỉnh dưới 0 dBFS.

### Nguồn giọng chiếu tướng của preview cũ

Bản thu “Zh-jiangjun.ogg” © 2009 Yue Tan, The Shtooka Project. Bản nghe thử trong thư mục Pixel được chuyển từ Ogg Vorbis sang WAV PCM 16-bit, giữ nguyên thời lượng, tốc độ và mức âm. Giấy phép của bản WAV là CC BY-SA 3.0 US. [Bản thu và ghi công trên Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Zh-jiangjun.ogg) · [CC BY-SA 3.0 US](https://creativecommons.org/licenses/by-sa/3.0/us/)
