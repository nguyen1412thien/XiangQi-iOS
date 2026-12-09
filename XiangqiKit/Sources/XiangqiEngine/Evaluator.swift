import Foundation
import XiangqiCore

public protocol Evaluator: Sendable {
    func evaluate(_ pos: Position) -> Int
}

public enum DefaultEvaluator {
    public static let shared: any Evaluator = {
        if let nnue = NNUEEvaluator.loadBundled() {
            return nnue
        }
        return ClassicalEvaluator()
    }()

    public static func make() -> any Evaluator {
        shared
    }
}
