import Foundation
import AVFoundation
import UIKit

enum CheckVoice: String, CaseIterable, Identifiable {
    case male = "check_zh_cn"
    case female = "check_zh_cn_alt"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .male: "Nam"
        case .female: "Nữ"
        }
    }
}
