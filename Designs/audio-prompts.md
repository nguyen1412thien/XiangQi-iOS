# Thiết kế âm thanh XiangQi-iOS

Dùng phần yêu cầu chung kèm **một dòng trong bảng** để tạo từng clip riêng. Bốn chủ đề hiện dùng hai nhóm âm tổng hợp trong app. Các prompt dưới đây định hướng bộ âm riêng cho từng chủ đề.

## Yêu cầu chung cho mọi prompt

> Create one isolated, responsive sound effect for a mobile Xiangqi game. Start immediately, with a clean transient and a short natural decay. Keep the main sound clear on a small phone speaker. No ambience bed, background music, or voice. Export mono PCM WAV, 44.1 kHz, 16-bit, without clipping.

| Chủ đề | Chọn quân · 40–90 ms | Đi quân · 70–140 ms | Ăn quân · 110–220 ms | Thắng / Thua · 350–650 ms mỗi âm |
| --- | --- | --- | --- | --- |
| **Cổ điển (Gỗ 2D)** · `classic` | A fingertip taps the rim of a polished hardwood Xiangqi disc. Soft, dry tick. | A hardwood disc settles onto a solid wooden board with one warm, rounded tok. | Two hardwood discs clack together, followed closely by a firm board knock. Solid and dry. | **Win:** Three rising muted wooden-bar notes with a warm resolve. **Loss:** Two descending wooden-bar notes that stop softly. |
| **Đền Đá Cổ (Pixel)** · `pixel` | One light chiseled-stone tick with a subtle retro game texture. | A carved stone disc lands on limestone. Bright click, short granular tail. | Two stone pieces collide with a sharp ceramic edge and a heavier second impact. | **Win:** Three rising bellstone notes with restrained 16-bit coloration. **Loss:** Two descending stone notes with a short hollow tail. |
| **Bản Đồ Cổ (Giấy Da)** · `paper-map` | A dry parchment flick as a small token lifts. | A small wooden token slides briefly over parchment and lands with a muted tap. | A firmer token strike with a single tight parchment crinkle underneath. | **Win:** Three rising, light guqin plucks with a clean resolve. **Loss:** Two descending damped string plucks. |
| **Hầm Ngục Tối (Pixel)** · `nulltale` | One quiet 8-bit menu blip. | One short 8-bit click. | A short, sharp 8-bit hit. | **Win:** Three rising low chiptune notes with a clear final pitch. **Loss:** Two descending chiptune notes that decay quickly. |

## Chiếu tướng · 将军

Dùng chung một câu **“将军！” (jiāngjūn)** bằng tiếng Phổ thông cho cả bốn chủ đề. Luật của Liên đoàn Cờ tướng châu Á ghi nhận đây là cách người chơi báo nước chiếu. [Asian Xiangqi Federation](https://www.asianxiangqi.org/English/AXF_rules_Eng.pdf#page=2)

**Mẫu giọng thật** khoảng 1,3 giây, giọng nữ của Yue Tan từ dự án Shtooka. Trang nguồn có trình phát và tệp Ogg gốc. Giấy phép CC BY-SA 3.0 US. Nếu dùng bản ghi hoặc bản chỉnh sửa, ghi công Yue Tan, dẫn nguồn và giấy phép, ghi rõ thay đổi nếu có, và giữ giấy phép tương thích cho bản chỉnh sửa. [Nghe và tải Zh-jiangjun.ogg](https://commons.wikimedia.org/wiki/File:Zh-jiangjun.ogg) · [CC BY-SA 3.0 US](https://creativecommons.org/licenses/by-sa/3.0/us/)

**Prompt thu âm hoặc tạo giọng**

> Native Mainland Mandarin speaker announcing a check during a Xiangqi match. Say exactly “将军！” once, pronounced jiāng jūn with two high-level first tones. Clear and decisive at conversational volume, with both syllables fully audible. Close-mic dry recording. No other words, music, echo, or sound effects. Aim for 0.6–1.0 seconds including a short natural tail. Export mono PCM WAV, 44.1 kHz, 16-bit.

Khi đưa vào app, phát câu này một lần qua `playCheck()`. Luồng hiện tại ưu tiên chiếu tướng khi cùng một nước vừa ăn quân vừa chiếu. Giữ câu báo chiếu rõ trên loa điện thoại và đồng bộ với tùy chọn bật/tắt âm thanh.

Đặt tên tệp theo dạng `<theme>_<event>.wav`, với mã chủ đề như trong bảng và sự kiện `select`, `move`, `capture`, `win`, `loss`. Dùng `check_zh_cn.wav` cho giọng chung.

## Mẫu đã chọn cho bản iOS

Các mẫu vào trận, đi quân và ăn quân được cắt đầu/đuôi, cân đỉnh và chuyển sang WAV mono 44,1 kHz. Các mẫu nhiều nhịp được lấy một đoạn, riêng jingle và tiếng mở bản đồ giữ trình tự gốc.

| Chủ đề | Vào trận | Đi quân | Ăn quân |
| --- | --- | --- | --- |
| Cổ điển | Cồng | Đi quân | Ăn quân |
| Đền Đá Cổ | Doom Bell | Clicking Large Stones Together 1 | Stone Hit |
| Bản Đồ Cổ | Unfold a map | Page Turn (1) | traditional stamp |
| Hầm Ngục Tối | `jingles-nes-03` | `click-8bit` | `Hit_01.wav` |

- Cổ điển dùng ba mẫu từ [gói âm thanh Xiangqi.com](https://www.xiangqi.com/help/sounds).
- Hai mẫu Kenney được lấy từ [SoundCN](https://github.com/kapishdima/soundcn) và dùng theo CC0. `Menu_Navigate_00.wav` (chọn quân) và `Hit_01.wav` (ăn quân) của Hầm Ngục Tối thuộc [8-Bit Sound Effects Library của Little Robot Sound Factory](https://opengameart.org/node/40529), CC BY 3.0. Bản trong app đã được cắt và cân mức.
- Ba mẫu Bản Đồ Cổ dùng CC0. [Breviceps](https://freesound.org/people/Breviceps/sounds/447931/), [OwlStorm](https://freesound.org/people/OwlStorm/sounds/151220/) và [I.fekry](https://freesound.org/people/I.fekry/sounds/470710/).
- Tiếng đi quân Đền Đá Cổ dùng [Clicking Large Stones Together 1 của F.M.Audio](https://freesound.org/people/F.M.Audio/sounds/570526/), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Bản MP3 nghe thử được chuyển sang WAV mono 44,1 kHz, cân mức và làm mờ nhẹ hai mép. Hầm Ngục Tối dùng `click-8bit` của Kenney. Tiếng ăn quân Đền Đá Cổ dùng [Stone Hit của CamoMano](https://freesound.org/people/CamoMano/sounds/431019/), CC0.
- Tiếng vào trận Đền Đá Cổ là [Doom Bell của Ev-Dawg](https://freesound.org/people/Ev-Dawg/sounds/335991/), CC BY-NC 3.0. Bản trong nhánh dùng đoạn đầu để kiểm thử phi thương mại.
- Cả bốn chủ đề dùng `check_zh_cn.wav`, câu “将军！” tổng hợp từ giọng nam `zm_010` của [Kokoro-82M-v1.1-zh](https://huggingface.co/hexgrad/Kokoro-82M-v1.1-zh) (mô hình Apache-2.0). Hai âm tiết dùng thanh một. Bản tích hợp bỏ khoảng lặng đầu/đuôi, cân mức và xuất WAV PCM mono 44,1 kHz.

### Chọn quân và kết trận của Đền Đá Cổ

- Chọn quân dùng một cú chạm từ [patting stone wall.wav của vestibule-door](https://freesound.org/people/vestibule-door/sounds/669723/), CC0.
- Thắng dùng [Perfect Gong của qubodup](https://freesound.org/people/qubodup/sounds/160513/), CC BY 4.0, dựa trên hai bản thu của Benboncan ([62588](https://freesound.org/people/Benboncan/sounds/62588/) và [62587](https://freesound.org/people/Benboncan/sounds/62587/)).
- Thua dùng [Vibraphone Sting của nomiqbomi](https://freesound.org/people/nomiqbomi/sounds/578406/), CC0.
- Các bản tích hợp được cắt đầu và đuôi, làm mờ hai mép, cân mức và xuất WAV PCM mono 44,1 kHz.
