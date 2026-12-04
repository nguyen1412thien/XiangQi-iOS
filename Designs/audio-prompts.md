# Thiết kế âm thanh XiangQi-iOS

Dùng phần yêu cầu chung kèm **một dòng trong bảng** để tạo từng clip riêng. Bốn chủ đề hiện dùng hai nhóm âm tổng hợp trong app. Các prompt dưới đây định hướng bộ âm riêng cho từng chủ đề.

## Yêu cầu chung cho mọi prompt

> Create one isolated, responsive sound effect for a mobile Xiangqi game. Start immediately, with a clean transient and a short natural decay. Keep the main sound clear on a small phone speaker. No ambience bed, background music, or voice. Export mono PCM WAV, 44.1 kHz, 16-bit, without clipping.

| Chủ đề | Chọn quân · 40–90 ms | Đi quân · 70–140 ms | Ăn quân · 110–220 ms | Thắng / Thua · 350–650 ms mỗi âm |
| --- | --- | --- | --- | --- |
| **Cổ điển (Gỗ 2D)** · `classic` | A fingertip taps the rim of a polished hardwood Xiangqi disc. Soft, dry tick. | A hardwood disc settles onto a solid wooden board with one warm, rounded tok. | Two hardwood discs clack together, followed closely by a firm board knock. Solid and dry. | **Win:** Three rising muted wooden-bar notes with a warm resolve. **Loss:** Two descending wooden-bar notes that stop softly. |
| **Đền Đá Cổ (Pixel)** · `pixel` | One light chiseled-stone tick with a subtle retro game texture. | A carved stone disc lands on limestone. Bright click, short granular tail. | Two stone pieces collide with a sharp ceramic edge and a heavier second impact. | **Win:** Three rising bellstone notes with restrained 16-bit coloration. **Loss:** Two descending stone notes with a short hollow tail. |
| **Bản Đồ Cổ (Giấy Da)** · `paper-map` | A dry parchment flick as a small token lifts. | A small wooden token slides briefly over parchment and lands with a muted tap. | A firmer token strike with a single tight parchment crinkle underneath. | **Win:** Three rising, light guqin plucks with a clean resolve. **Loss:** Two descending damped string plucks. |
| **Hầm Ngục Tối (Pixel)** · `nulltale` | A quiet obsidian tick with a faint dark pulse. | A heavy dark-stone token lands on slate with a compact, low-mid thud and a short stone tick. | A brittle obsidian crack layered over a compact stone impact, with a brief chamber reflection. | **Win:** Three rising low chiptune notes with a clear final pitch. **Loss:** Two descending hollow synth notes that decay quickly. |

## Chiếu tướng · 将军

Dùng chung một câu **“将军！” (jiāngjūn)** bằng tiếng Phổ thông cho cả bốn chủ đề. Luật của Liên đoàn Cờ tướng châu Á ghi nhận đây là cách người chơi báo nước chiếu. [Asian Xiangqi Federation](https://www.asianxiangqi.org/English/AXF_rules_Eng.pdf#page=2)

**Mẫu giọng thật** khoảng 1,3 giây, giọng nữ của Yue Tan từ dự án Shtooka. Trang nguồn có trình phát và tệp Ogg gốc. Giấy phép CC BY-SA 3.0 US. Nếu dùng bản ghi hoặc bản chỉnh sửa, ghi công Yue Tan, dẫn nguồn và giấy phép, ghi rõ thay đổi nếu có, và giữ giấy phép tương thích cho bản chỉnh sửa. [Nghe và tải Zh-jiangjun.ogg](https://commons.wikimedia.org/wiki/File:Zh-jiangjun.ogg) · [CC BY-SA 3.0 US](https://creativecommons.org/licenses/by-sa/3.0/us/)

**Prompt thu âm hoặc tạo giọng**

> Native Mainland Mandarin speaker announcing a check during a Xiangqi match. Say exactly “将军！” once, pronounced jiāng jūn with two high-level first tones. Clear and decisive at conversational volume, with both syllables fully audible. Close-mic dry recording. No other words, music, echo, or sound effects. Aim for 0.6–1.0 seconds including a short natural tail. Export mono PCM WAV, 44.1 kHz, 16-bit.

Khi đưa vào app, phát câu này một lần qua `playCheck()`. Luồng hiện tại ưu tiên chiếu tướng khi cùng một nước vừa ăn quân vừa chiếu. Giữ câu báo chiếu rõ trên loa điện thoại và đồng bộ với tùy chọn bật/tắt âm thanh.

Đặt tên tệp theo dạng `<theme>_<event>.wav`, với mã chủ đề như trong bảng và sự kiện `select`, `move`, `capture`, `win`, `loss`. Dùng `check_zh_cn.wav` cho giọng chung.
