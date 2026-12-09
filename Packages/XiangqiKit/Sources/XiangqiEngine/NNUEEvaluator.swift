import Foundation
import XiangqiCore

/// HalfKA NNUE evaluator:
/// Input (9 king buckets * 14 piece types * 90 squares) -> 256x2 (SCReLU, Int16) -> 16 (Int8) -> 32 -> 1
/// Falls back to ClassicalEvaluator when no `xiangqi.nnue` weights file is present.
public struct NNUEEvaluator: Evaluator, Sendable {
    public static let ftDim = 256
    public static let l1Dim = 16
    public static let l2Dim = 32
    public static let numKingBuckets = 9
    public static let numPiecePlanes = 14
    public static let numSquares = 90
    public static let inputSize = numKingBuckets * numPiecePlanes * numSquares

    private static let magic: UInt32 = 0x4E4E5158 // "XQNN"
    private static let qa: Int32 = 255
    private static let qb: Int32 = 64
    private static let outputScale: Int32 = 400

    private let ftWeights: [Int16]   // inputSize * 256
    private let ftBias: [Int16]      // 256
    private let l1Weights: [Int8]    // 512 * 16
    private let l1WeightsT: [Int8]   // 16 * 512 (transposed for contiguous dot product)
    private let l1Bias: [Int32]      // 16
    private let l2Weights: [Int8]    // 16 * 32
    private let l2Bias: [Int32]      // 32
    private let outWeights: [Int8]   // 32
    private let outBias: Int32
    private let fallback = ClassicalEvaluator()
    public let isLoaded: Bool

    public final class AccumulatorStack {
        public let capacity: Int
        var red: [Int16]
        var black: [Int16]
        var scBuf: [Int32]

        public init(capacity: Int = 72) {
            self.capacity = capacity
            self.red = [Int16](repeating: 0, count: capacity * NNUEEvaluator.ftDim)
            self.black = [Int16](repeating: 0, count: capacity * NNUEEvaluator.ftDim)
            self.scBuf = [Int32](repeating: 0, count: NNUEEvaluator.ftDim * 2)
        }
    }

    public init(url: URL?) {
        guard let url, let data = try? Data(contentsOf: url) else {
            self.ftWeights = []
            self.ftBias = []
            self.l1Weights = []
            self.l1WeightsT = []
            self.l1Bias = []
            self.l2Weights = []
            self.l2Bias = []
            self.outWeights = []
            self.outBias = 0
            self.isLoaded = false
            return
        }

        let ftCount = Self.inputSize * Self.ftDim
        let l1Count = (Self.ftDim * 2) * Self.l1Dim
        let l2Count = Self.l1Dim * Self.l2Dim
        let expectedBytes =
            20 +
            ftCount * 2 +
            Self.ftDim * 2 +
            l1Count +
            Self.l1Dim * 4 +
            l2Count +
            Self.l2Dim * 4 +
            Self.l2Dim +
            4

        guard data.count == expectedBytes else {
            self.ftWeights = []
            self.ftBias = []
            self.l1Weights = []
            self.l1WeightsT = []
            self.l1Bias = []
            self.l2Weights = []
            self.l2Bias = []
            self.outWeights = []
            self.outBias = 0
            self.isLoaded = false
            return
        }

        var offset = 0
        func readU32() -> UInt32 {
            let v = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) }
            offset += 4
            return UInt32(littleEndian: v)
        }
        func readI32() -> Int32 {
            Int32(bitPattern: readU32())
        }

        let fileMagic = readU32()
        let version = readU32()
        let fileFt = Int(readU32())
        let fileL1 = Int(readU32())
        let fileL2 = Int(readU32())

        guard fileMagic == Self.magic, version == 1,
              fileFt == Self.ftDim, fileL1 == Self.l1Dim, fileL2 == Self.l2Dim else {
            self.ftWeights = []
            self.ftBias = []
            self.l1Weights = []
            self.l1WeightsT = []
            self.l1Bias = []
            self.l2Weights = []
            self.l2Bias = []
            self.outWeights = []
            self.outBias = 0
            self.isLoaded = false
            return
        }

        var ftw = [Int16](repeating: 0, count: ftCount)
        data.withUnsafeBytes { raw in
            for i in 0..<ftCount {
                ftw[i] = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: offset + i * 2, as: Int16.self))
            }
        }
        offset += ftCount * 2

        var ftb = [Int16](repeating: 0, count: Self.ftDim)
        data.withUnsafeBytes { raw in
            for i in 0..<Self.ftDim {
                ftb[i] = Int16(littleEndian: raw.loadUnaligned(fromByteOffset: offset + i * 2, as: Int16.self))
            }
        }
        offset += Self.ftDim * 2

        var l1w = [Int8](repeating: 0, count: l1Count)
        data.withUnsafeBytes { raw in
            for i in 0..<l1Count {
                l1w[i] = raw.load(fromByteOffset: offset + i, as: Int8.self)
            }
        }
        offset += l1Count

        let l1In = Self.ftDim * 2
        var l1wT = [Int8](repeating: 0, count: l1Count)
        for j in 0..<Self.l1Dim {
            let jBase = j * l1In
            for k in 0..<l1In {
                l1wT[jBase + k] = l1w[k * Self.l1Dim + j]
            }
        }

        var l1b = [Int32](repeating: 0, count: Self.l1Dim)
        for i in 0..<Self.l1Dim { l1b[i] = readI32() }

        var l2w = [Int8](repeating: 0, count: l2Count)
        data.withUnsafeBytes { raw in
            for i in 0..<l2Count {
                l2w[i] = raw.load(fromByteOffset: offset + i, as: Int8.self)
            }
        }
        offset += l2Count

        var l2b = [Int32](repeating: 0, count: Self.l2Dim)
        for i in 0..<Self.l2Dim { l2b[i] = readI32() }

        var ow = [Int8](repeating: 0, count: Self.l2Dim)
        data.withUnsafeBytes { raw in
            for i in 0..<Self.l2Dim {
                ow[i] = raw.load(fromByteOffset: offset + i, as: Int8.self)
            }
        }
        offset += Self.l2Dim

        let ob = readI32()

        self.ftWeights = ftw
        self.ftBias = ftb
        self.l1Weights = l1w
        self.l1WeightsT = l1wT
        self.l1Bias = l1b
        self.l2Weights = l2w
        self.l2Bias = l2b
        self.outWeights = ow
        self.outBias = ob
        self.isLoaded = true
    }

    public static func loadBundled() -> NNUEEvaluator? {
        guard let url = Bundle.module.url(forResource: "xiangqi", withExtension: "nnue") else {
            return nil
        }
        let evaluator = NNUEEvaluator(url: url)
        return evaluator.isLoaded ? evaluator : nil
    }

    @inline(__always)
    private static func kingBucket(_ sq: Int, perspective: Side) -> Int {
        guard sq >= 0 else { return 4 }
        let r = perspective == .red ? (sq / 9) : (9 - (sq / 9))
        let c = sq % 9
        let pr = max(0, min(2, r - 7))
        let pc = max(0, min(2, c - 3))
        return pr * 3 + pc
    }

    @inline(__always)
    private static func redFeatureBase(bucket: Int, code: Int, sq: Int) -> Int {
        ((bucket * numPiecePlanes + (code - 1)) * numSquares + sq) * ftDim
    }

    @inline(__always)
    private static func blackFeatureBase(bucket: Int, code: Int, sq: Int) -> Int {
        let plane = (code <= 7 ? code + 7 : code - 7) - 1
        let flippedSq = (9 - (sq / 9)) * 9 + (sq % 9)
        return ((bucket * numPiecePlanes + plane) * numSquares + flippedSq) * ftDim
    }

    public func refreshAccumulator(_ stack: AccumulatorStack, ply: Int, pos: Position) {
        guard isLoaded else { return }
        refreshRed(stack, ply: ply, pos: pos)
        refreshBlack(stack, ply: ply, pos: pos)
    }

    private func refreshRed(_ stack: AccumulatorStack, ply: Int, pos: Position) {
        let dstOff = ply * Self.ftDim
        let redBucket = Self.kingBucket(pos.kingSq.0, perspective: .red)
        let sqArr = pos.sq
        stack.red.withUnsafeMutableBufferPointer { rBuf in
            ftBias.withUnsafeBufferPointer { bBuf in
                for k in 0..<Self.ftDim {
                    rBuf[dstOff + k] = bBuf[k]
                }
            }
            ftWeights.withUnsafeBufferPointer { wBuf in
                for sideIdx in 0..<2 {
                    let start = sideIdx == 0 ? 0 : 16
                    let count = sideIdx == 0 ? pos.pieceCount.0 : pos.pieceCount.1
                    for i in 0..<count {
                        let s = pos.pieceSq[start + i]
                        let code = Int(sqArr[s])
                        let wBase = Self.redFeatureBase(bucket: redBucket, code: code, sq: s)
                        var k = 0
                        while k < Self.ftDim {
                            let v = SIMD8<Int16>(
                                rBuf[dstOff + k], rBuf[dstOff + k + 1], rBuf[dstOff + k + 2], rBuf[dstOff + k + 3],
                                rBuf[dstOff + k + 4], rBuf[dstOff + k + 5], rBuf[dstOff + k + 6], rBuf[dstOff + k + 7]
                            )
                            let w = SIMD8<Int16>(
                                wBuf[wBase + k], wBuf[wBase + k + 1], wBuf[wBase + k + 2], wBuf[wBase + k + 3],
                                wBuf[wBase + k + 4], wBuf[wBase + k + 5], wBuf[wBase + k + 6], wBuf[wBase + k + 7]
                            )
                            let res = v &+ w
                            rBuf[dstOff + k] = res[0]; rBuf[dstOff + k + 1] = res[1]
                            rBuf[dstOff + k + 2] = res[2]; rBuf[dstOff + k + 3] = res[3]
                            rBuf[dstOff + k + 4] = res[4]; rBuf[dstOff + k + 5] = res[5]
                            rBuf[dstOff + k + 6] = res[6]; rBuf[dstOff + k + 7] = res[7]
                            k += 8
                        }
                    }
                }
            }
        }
    }

    private func refreshBlack(_ stack: AccumulatorStack, ply: Int, pos: Position) {
        let dstOff = ply * Self.ftDim
        let blackBucket = Self.kingBucket(pos.kingSq.1, perspective: .black)
        let sqArr = pos.sq
        stack.black.withUnsafeMutableBufferPointer { bAccBuf in
            ftBias.withUnsafeBufferPointer { bBuf in
                for k in 0..<Self.ftDim {
                    bAccBuf[dstOff + k] = bBuf[k]
                }
            }
            ftWeights.withUnsafeBufferPointer { wBuf in
                for sideIdx in 0..<2 {
                    let start = sideIdx == 0 ? 0 : 16
                    let count = sideIdx == 0 ? pos.pieceCount.0 : pos.pieceCount.1
                    for i in 0..<count {
                        let s = pos.pieceSq[start + i]
                        let code = Int(sqArr[s])
                        let wBase = Self.blackFeatureBase(bucket: blackBucket, code: code, sq: s)
                        var k = 0
                        while k < Self.ftDim {
                            let v = SIMD8<Int16>(
                                bAccBuf[dstOff + k], bAccBuf[dstOff + k + 1], bAccBuf[dstOff + k + 2], bAccBuf[dstOff + k + 3],
                                bAccBuf[dstOff + k + 4], bAccBuf[dstOff + k + 5], bAccBuf[dstOff + k + 6], bAccBuf[dstOff + k + 7]
                            )
                            let w = SIMD8<Int16>(
                                wBuf[wBase + k], wBuf[wBase + k + 1], wBuf[wBase + k + 2], wBuf[wBase + k + 3],
                                wBuf[wBase + k + 4], wBuf[wBase + k + 5], wBuf[wBase + k + 6], wBuf[wBase + k + 7]
                            )
                            let res = v &+ w
                            bAccBuf[dstOff + k] = res[0]; bAccBuf[dstOff + k + 1] = res[1]
                            bAccBuf[dstOff + k + 2] = res[2]; bAccBuf[dstOff + k + 3] = res[3]
                            bAccBuf[dstOff + k + 4] = res[4]; bAccBuf[dstOff + k + 5] = res[5]
                            bAccBuf[dstOff + k + 6] = res[6]; bAccBuf[dstOff + k + 7] = res[7]
                            k += 8
                        }
                    }
                }
            }
        }
    }

    @inline(__always)
    public func copyAccumulator(_ stack: AccumulatorStack, from srcPly: Int, to dstPly: Int) {
        let srcOff = srcPly * Self.ftDim
        let dstOff = dstPly * Self.ftDim
        stack.red.withUnsafeMutableBufferPointer { buf in
            for k in 0..<Self.ftDim { buf[dstOff + k] = buf[srcOff + k] }
        }
        stack.black.withUnsafeMutableBufferPointer { buf in
            for k in 0..<Self.ftDim { buf[dstOff + k] = buf[srcOff + k] }
        }
    }

    @inline(__always)
    private func updateHalf(
        _ arr: inout [Int16],
        srcOff: Int,
        dstOff: Int,
        subBase: Int,
        addBase: Int,
        capBase: Int
    ) {
        arr.withUnsafeMutableBufferPointer { buf in
            ftWeights.withUnsafeBufferPointer { wBuf in
                var k = 0
                if capBase >= 0 {
                    while k < Self.ftDim {
                        let v = SIMD8<Int16>(
                            buf[srcOff + k], buf[srcOff + k + 1], buf[srcOff + k + 2], buf[srcOff + k + 3],
                            buf[srcOff + k + 4], buf[srcOff + k + 5], buf[srcOff + k + 6], buf[srcOff + k + 7]
                        )
                        let ws = SIMD8<Int16>(
                            wBuf[subBase + k], wBuf[subBase + k + 1], wBuf[subBase + k + 2], wBuf[subBase + k + 3],
                            wBuf[subBase + k + 4], wBuf[subBase + k + 5], wBuf[subBase + k + 6], wBuf[subBase + k + 7]
                        )
                        let wa = SIMD8<Int16>(
                            wBuf[addBase + k], wBuf[addBase + k + 1], wBuf[addBase + k + 2], wBuf[addBase + k + 3],
                            wBuf[addBase + k + 4], wBuf[addBase + k + 5], wBuf[addBase + k + 6], wBuf[addBase + k + 7]
                        )
                        let wc = SIMD8<Int16>(
                            wBuf[capBase + k], wBuf[capBase + k + 1], wBuf[capBase + k + 2], wBuf[capBase + k + 3],
                            wBuf[capBase + k + 4], wBuf[capBase + k + 5], wBuf[capBase + k + 6], wBuf[capBase + k + 7]
                        )
                        let res = v &- ws &+ wa &- wc
                        buf[dstOff + k] = res[0]; buf[dstOff + k + 1] = res[1]
                        buf[dstOff + k + 2] = res[2]; buf[dstOff + k + 3] = res[3]
                        buf[dstOff + k + 4] = res[4]; buf[dstOff + k + 5] = res[5]
                        buf[dstOff + k + 6] = res[6]; buf[dstOff + k + 7] = res[7]
                        k += 8
                    }
                } else {
                    while k < Self.ftDim {
                        let v = SIMD8<Int16>(
                            buf[srcOff + k], buf[srcOff + k + 1], buf[srcOff + k + 2], buf[srcOff + k + 3],
                            buf[srcOff + k + 4], buf[srcOff + k + 5], buf[srcOff + k + 6], buf[srcOff + k + 7]
                        )
                        let ws = SIMD8<Int16>(
                            wBuf[subBase + k], wBuf[subBase + k + 1], wBuf[subBase + k + 2], wBuf[subBase + k + 3],
                            wBuf[subBase + k + 4], wBuf[subBase + k + 5], wBuf[subBase + k + 6], wBuf[subBase + k + 7]
                        )
                        let wa = SIMD8<Int16>(
                            wBuf[addBase + k], wBuf[addBase + k + 1], wBuf[addBase + k + 2], wBuf[addBase + k + 3],
                            wBuf[addBase + k + 4], wBuf[addBase + k + 5], wBuf[addBase + k + 6], wBuf[addBase + k + 7]
                        )
                        let res = v &- ws &+ wa
                        buf[dstOff + k] = res[0]; buf[dstOff + k + 1] = res[1]
                        buf[dstOff + k + 2] = res[2]; buf[dstOff + k + 3] = res[3]
                        buf[dstOff + k + 4] = res[4]; buf[dstOff + k + 5] = res[5]
                        buf[dstOff + k + 6] = res[6]; buf[dstOff + k + 7] = res[7]
                        k += 8
                    }
                }
            }
        }
    }

    @inline(__always)
    public func pushMove(
        _ stack: AccumulatorStack,
        from srcPly: Int,
        to dstPly: Int,
        posAfterMove: Position,
        fromSq: Int,
        toSq: Int,
        movedCode: Int,
        capturedCode: Int
    ) {
        let srcOff = srcPly * Self.ftDim
        let dstOff = dstPly * Self.ftDim

        // Red perspective
        if movedCode == 1 && Self.kingBucket(fromSq, perspective: .red) != Self.kingBucket(toSq, perspective: .red) {
            refreshRed(stack, ply: dstPly, pos: posAfterMove)
        } else {
            let redBucket = Self.kingBucket(posAfterMove.kingSq.0, perspective: .red)
            let subBase = Self.redFeatureBase(bucket: redBucket, code: movedCode, sq: fromSq)
            let addBase = Self.redFeatureBase(bucket: redBucket, code: movedCode, sq: toSq)
            let capBase = capturedCode != 0 ? Self.redFeatureBase(bucket: redBucket, code: capturedCode, sq: toSq) : -1
            updateHalf(&stack.red, srcOff: srcOff, dstOff: dstOff, subBase: subBase, addBase: addBase, capBase: capBase)
        }

        // Black perspective
        if movedCode == 8 && Self.kingBucket(fromSq, perspective: .black) != Self.kingBucket(toSq, perspective: .black) {
            refreshBlack(stack, ply: dstPly, pos: posAfterMove)
        } else {
            let blackBucket = Self.kingBucket(posAfterMove.kingSq.1, perspective: .black)
            let subBase = Self.blackFeatureBase(bucket: blackBucket, code: movedCode, sq: fromSq)
            let addBase = Self.blackFeatureBase(bucket: blackBucket, code: movedCode, sq: toSq)
            let capBase = capturedCode != 0 ? Self.blackFeatureBase(bucket: blackBucket, code: capturedCode, sq: toSq) : -1
            updateHalf(&stack.black, srcOff: srcOff, dstOff: dstOff, subBase: subBase, addBase: addBase, capBase: capBase)
        }
    }

    @inline(__always)
    public func evaluate(sideToMove: Side, stack: AccumulatorStack, ply: Int) -> Int {
        let off = ply * Self.ftDim
        let ft = Self.ftDim
        let l1In = ft * 2

        // Precompute SCReLU activations once for both perspectives
        stack.scBuf.withUnsafeMutableBufferPointer { sc in
            if sideToMove == .red {
                stack.red.withUnsafeBufferPointer { usBuf in
                    for k in 0..<ft {
                        let x = max(0, min(Self.qa, Int32(usBuf[off + k])))
                        sc[k] = (x * x) / Self.qa
                    }
                }
                stack.black.withUnsafeBufferPointer { themBuf in
                    for k in 0..<ft {
                        let x = max(0, min(Self.qa, Int32(themBuf[off + k])))
                        sc[ft + k] = (x * x) / Self.qa
                    }
                }
            } else {
                stack.black.withUnsafeBufferPointer { usBuf in
                    for k in 0..<ft {
                        let x = max(0, min(Self.qa, Int32(usBuf[off + k])))
                        sc[k] = (x * x) / Self.qa
                    }
                }
                stack.red.withUnsafeBufferPointer { themBuf in
                    for k in 0..<ft {
                        let x = max(0, min(Self.qa, Int32(themBuf[off + k])))
                        sc[ft + k] = (x * x) / Self.qa
                    }
                }
            }
        }

        // L1 (using transposed contiguous weights)
        var l1Out = [Int32](repeating: 0, count: Self.l1Dim)
        stack.scBuf.withUnsafeBufferPointer { sc in
            l1WeightsT.withUnsafeBufferPointer { wT in
                for j in 0..<Self.l1Dim {
                    var sum: Int32 = l1Bias[j]
                    let jBase = j * l1In
                    for k in 0..<l1In {
                        sum += sc[k] * Int32(wT[jBase + k])
                    }
                    l1Out[j] = max(0, min(Self.qa, sum / Self.qb))
                }
            }
        }

        // L2
        var l2Out = [Int32](repeating: 0, count: Self.l2Dim)
        for j in 0..<Self.l2Dim {
            var sum: Int32 = l2Bias[j]
            for k in 0..<Self.l1Dim {
                sum += l1Out[k] * Int32(l2Weights[k * Self.l2Dim + j])
            }
            l2Out[j] = max(0, min(Self.qa, sum / Self.qb))
        }

        // Output
        var outSum: Int32 = outBias
        for k in 0..<Self.l2Dim {
            outSum += l2Out[k] * Int32(outWeights[k])
        }
        return Int((outSum * Self.outputScale) / (Self.qa * Self.qb))
    }

    public func evaluate(_ pos: Position) -> Int {
        guard isLoaded else {
            return fallback.evaluate(pos)
        }
        let stack = AccumulatorStack(capacity: 1)
        refreshAccumulator(stack, ply: 0, pos: pos)
        return evaluate(sideToMove: pos.sideToMove, stack: stack, ply: 0)
    }
}
