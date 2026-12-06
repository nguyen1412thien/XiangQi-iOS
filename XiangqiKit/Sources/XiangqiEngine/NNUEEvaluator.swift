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
    private let l1Bias: [Int32]      // 16
    private let l2Weights: [Int8]    // 16 * 32
    private let l2Bias: [Int32]      // 32
    private let outWeights: [Int8]   // 32
    private let outBias: Int32
    private let fallback = ClassicalEvaluator()
    private let isLoaded: Bool

    public init(url: URL?) {
        guard let url, let data = try? Data(contentsOf: url) else {
            self.ftWeights = []
            self.ftBias = []
            self.l1Weights = []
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

    public func evaluate(_ pos: Position) -> Int {
        guard isLoaded else {
            return fallback.evaluate(pos)
        }

        let us = pos.sideToMove
        let usKSq = us == .red ? pos.kingSq.0 : pos.kingSq.1
        let themKSq = us == .red ? pos.kingSq.1 : pos.kingSq.0
        let usBucket = Self.kingBucket(usKSq, perspective: us)
        let themBucket = Self.kingBucket(themKSq, perspective: us.opposite)

        var accUs = ftBias
        var accThem = ftBias

        // Accumulate active features using SIMD8<Int16>
        let sqArr = pos.sq
        for sideIdx in 0..<2 {
            let start = sideIdx == 0 ? 0 : 16
            let count = sideIdx == 0 ? pos.pieceCount.0 : pos.pieceCount.1
            for i in 0..<count {
                let s = pos.pieceSq[start + i]
                let code = Int(sqArr[s]) // 1...14

                // Perspective of `us`
                let usPlane: Int
                let usSq: Int
                if us == .red {
                    usPlane = code - 1
                    usSq = s
                } else {
                    usPlane = (code <= 7 ? code + 7 : code - 7) - 1
                    usSq = (9 - (s / 9)) * 9 + (s % 9)
                }
                let usFeat = (usBucket * Self.numPiecePlanes + usPlane) * Self.numSquares + usSq
                let usBase = usFeat * Self.ftDim

                // Perspective of `them`
                let themPlane: Int
                let themSq: Int
                if us == .black {
                    themPlane = code - 1
                    themSq = s
                } else {
                    themPlane = (code <= 7 ? code + 7 : code - 7) - 1
                    themSq = (9 - (s / 9)) * 9 + (s % 9)
                }
                let themFeat = (themBucket * Self.numPiecePlanes + themPlane) * Self.numSquares + themSq
                let themBase = themFeat * Self.ftDim

                accUs.withUnsafeMutableBufferPointer { uBuf in
                    accThem.withUnsafeMutableBufferPointer { tBuf in
                        ftWeights.withUnsafeBufferPointer { wBuf in
                            var k = 0
                            while k < Self.ftDim {
                                let vu = SIMD8<Int16>(
                                    uBuf[k], uBuf[k+1], uBuf[k+2], uBuf[k+3],
                                    uBuf[k+4], uBuf[k+5], uBuf[k+6], uBuf[k+7]
                                )
                                let wu = SIMD8<Int16>(
                                    wBuf[usBase + k], wBuf[usBase + k+1], wBuf[usBase + k+2], wBuf[usBase + k+3],
                                    wBuf[usBase + k+4], wBuf[usBase + k+5], wBuf[usBase + k+6], wBuf[usBase + k+7]
                                )
                                let ru = vu &+ wu
                                uBuf[k] = ru[0]; uBuf[k+1] = ru[1]; uBuf[k+2] = ru[2]; uBuf[k+3] = ru[3]
                                uBuf[k+4] = ru[4]; uBuf[k+5] = ru[5]; uBuf[k+6] = ru[6]; uBuf[k+7] = ru[7]

                                let vt = SIMD8<Int16>(
                                    tBuf[k], tBuf[k+1], tBuf[k+2], tBuf[k+3],
                                    tBuf[k+4], tBuf[k+5], tBuf[k+6], tBuf[k+7]
                                )
                                let wt = SIMD8<Int16>(
                                    wBuf[themBase + k], wBuf[themBase + k+1], wBuf[themBase + k+2], wBuf[themBase + k+3],
                                    wBuf[themBase + k+4], wBuf[themBase + k+5], wBuf[themBase + k+6], wBuf[themBase + k+7]
                                )
                                let rt = vt &+ wt
                                tBuf[k] = rt[0]; tBuf[k+1] = rt[1]; tBuf[k+2] = rt[2]; tBuf[k+3] = rt[3]
                                tBuf[k+4] = rt[4]; tBuf[k+5] = rt[5]; tBuf[k+6] = rt[6]; tBuf[k+7] = rt[7]
                                k += 8
                            }
                        }
                    }
                }
            }
        }

        // SCReLU + L1
        var l1Out = [Int32](repeating: 0, count: Self.l1Dim)
        for j in 0..<Self.l1Dim {
            var sum: Int32 = l1Bias[j]
            let wColBase = j
            for k in 0..<Self.ftDim {
                let x = max(0, min(Self.qa, Int32(accUs[k])))
                let sc = (x * x) / Self.qa
                sum += sc * Int32(l1Weights[k * Self.l1Dim + wColBase])
            }
            for k in 0..<Self.ftDim {
                let x = max(0, min(Self.qa, Int32(accThem[k])))
                let sc = (x * x) / Self.qa
                sum += sc * Int32(l1Weights[(Self.ftDim + k) * Self.l1Dim + wColBase])
            }
            l1Out[j] = max(0, min(Self.qa, sum / Self.qb))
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
}
