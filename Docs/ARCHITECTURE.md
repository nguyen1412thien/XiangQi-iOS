# Kiến trúc thư mục — XiangQi-iOS

Target dùng `PBXFileSystemSynchronizedRootGroup` trỏ vào `XiangQi-iOS/`: mọi file trong thư mục
này tự động vào target, **không cần sửa `project.pbxproj`** khi thêm/di chuyển file.

```
XiangQi-iOS/
├── App/                  Entry point (@main)
├── Core/                 Logic thuần, không phụ thuộc UI (chỉ Foundation)
│   ├── Models/           Piece, Side, Move, MoveRecord, GameMode
│   ├── Rules/            XiangqiEngine (+Notation, +Repetition)
│   └── AI/               XiangqiAI (facade) + XiangqiSearch (+FastBoard, +MoveGeneration,
│                         +Evaluation, +AlphaBeta, +OpeningBook, +RootSearch)
├── Features/             Mỗi tính năng một thư mục
│   ├── Match/
│   │   ├── Views/        MatchView (+MainMenu, +GameScreen, +Toolbar, +GameOver)
│   │   ├── ViewModel/    GameViewModel (+Lifecycle, +Replay, +Coach, +Saves, +PvPRoom, +PvPSync)
│   │   ├── Components/   MatchClockView, MatchMenuView
│   │   └── Board/        SpriteKitBoardView, WoodGrainArt, XiangqiBoardScene (+BoardSurface,
│   │                     +Pieces, +MoveAnimation, +PieceRendering, +Hints, +Ambience, +Interaction)
│   ├── Coach/            XiangqiCoach, CoachChatSheet, ChatMessage
│   ├── History/          MoveHistorySheet, ReplayControls
│   ├── PvP/              PvPService, PvPRoomModels, PvPLobbySheet
│   ├── Saves/            SavedGame, SavedGamesSheet
│   ├── Setup/            AISettings, AISetupSheet
│   └── Settings/         SettingsSheet
├── Shared/               Dùng chung giữa các feature
│   ├── Audio/            SoundManager, AudioPlayback, CheckVoice
│   ├── Theme/            VisualTheme/PieceStyle, ThemeBackdropView, WoodGrainResultMark
│   ├── Resources/        AssetLoader
│   └── UI/               Glass components
└── Resources/            Assets.xcassets, Assets/, Audio/, Fonts/ (bundle resources)

Config/                   Info.plist
Designs/                  Tài liệu thiết kế, preview (KHÔNG nằm trong target)
Docs/                     Tài liệu kỹ thuật (`ARCHITECTURE.md`, `DESIGN_RULES.md`)
```

## Quy tắc
- File Swift mục tiêu ≤ ~400 dòng. Type lớn tách bằng `extension` theo trách nhiệm,
  đặt tên `Type+Responsibility.swift`, cùng thư mục với type gốc.
- Stored properties chỉ nằm trong file gốc của type (Swift không cho stored property trong extension).
- Thành viên dùng chéo giữa các file extension để mức `internal` (không `private`).
- `Core/` không import SwiftUI/UIKit/SpriteKit.
- Thêm tài nguyên: đặt trong `Resources/`; tên file phải duy nhất trong toàn bundle
  (synchronized group copy phẳng vào bundle root).
- Màu sắc & chủ đề UI: tuân thủ [DESIGN_RULES.md](file:///Users/nguyenthien1412/Documents/ChineseChess/XiangQi-iOS/Docs/DESIGN_RULES.md) (mọi token màu đặt trong `VisualTheme`, không hardcode màu chủ đạo trong View).
