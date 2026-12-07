// Linux-only stand-in for the few Accelerate/vDSP calls SignalAnalyzer uses,
// so the *unchanged* app source can be compiled and tested off-device.
// Semantics follow Apple's documentation (vDSP_fft_zrip output is 2·X[k], packed).
@_exported import Foundation

public typealias vDSP_Length = UInt
public typealias vDSP_Stride = Int
public typealias FFTRadix = Int32
public typealias FFTDirection = Int32
public let kFFTRadix2: Int32 = 0
public let FFT_FORWARD: Int32 = 1

public final class FFTSetupBox { let log2n: UInt; init(_ l: UInt) { log2n = l } }
public typealias FFTSetup = FFTSetupBox

public struct DSPComplex { public var real: Float; public var imag: Float }
public struct DSPSplitComplex {
    public var realp: UnsafeMutablePointer<Float>
    public var imagp: UnsafeMutablePointer<Float>
    public init(realp: UnsafeMutablePointer<Float>, imagp: UnsafeMutablePointer<Float>) {
        self.realp = realp; self.imagp = imagp
    }
}

public func vDSP_create_fftsetup(_ log2n: vDSP_Length, _ radix: FFTRadix) -> FFTSetup? { FFTSetupBox(log2n) }
public func vDSP_destroy_fftsetup(_ s: FFTSetup) {}

public func vDSP_rmsqv(_ a: UnsafePointer<Float>, _ ia: vDSP_Stride, _ c: UnsafeMutablePointer<Float>, _ n: vDSP_Length) {
    var s: Double = 0
    for i in 0..<Int(n) { let v = Double(a[i * ia]); s += v * v }
    c.pointee = n == 0 ? 0 : Float((s / Double(n)).squareRoot())
}
public func vDSP_maxmgv(_ a: UnsafePointer<Float>, _ ia: vDSP_Stride, _ c: UnsafeMutablePointer<Float>, _ n: vDSP_Length) {
    var m: Float = 0
    for i in 0..<Int(n) { m = max(m, abs(a[i * ia])) }
    c.pointee = m
}
public func vDSP_vmul(_ a: UnsafePointer<Float>, _ ia: vDSP_Stride, _ b: UnsafePointer<Float>, _ ib: vDSP_Stride,
                      _ c: UnsafeMutablePointer<Float>, _ ic: vDSP_Stride, _ n: vDSP_Length) {
    for i in 0..<Int(n) { c[i * ic] = a[i * ia] * b[i * ib] }
}
public func vDSP_ctoz(_ c: UnsafePointer<DSPComplex>, _ ic: vDSP_Stride, _ z: UnsafePointer<DSPSplitComplex>,
                      _ iz: vDSP_Stride, _ n: vDSP_Length) {
    let s = z.pointee
    for i in 0..<Int(n) { s.realp[i * iz] = c[i * ic / 2].real; s.imagp[i * iz] = c[i * ic / 2].imag }
}
public func vDSP_fft_zrip(_ setup: FFTSetup, _ z: UnsafePointer<DSPSplitComplex>, _ iz: vDSP_Stride,
                          _ log2n: vDSP_Length, _ dir: FFTDirection) {
    let s = z.pointee
    let n = 1 << Int(log2n), half = n / 2
    var x = [Double](repeating: 0, count: n)
    for i in 0..<half { x[2 * i] = Double(s.realp[i]); x[2 * i + 1] = Double(s.imagp[i]) }
    var re = x, im = [Double](repeating: 0, count: n)
    // iterative radix-2 FFT
    var j = 0
    for i in 1..<n {
        var bit = n >> 1
        while j & bit != 0 { j ^= bit; bit >>= 1 }
        j |= bit
        if i < j { re.swapAt(i, j); im.swapAt(i, j) }
    }
    var len = 2
    while len <= n {
        let ang = -2 * Double.pi / Double(len)
        for start in stride(from: 0, to: n, by: len) {
            for k in 0..<len / 2 {
                let wr = cos(ang * Double(k)), wi = sin(ang * Double(k))
                let a = start + k, b = a + len / 2
                let tr = re[b] * wr - im[b] * wi, ti = re[b] * wi + im[b] * wr
                re[b] = re[a] - tr; im[b] = im[a] - ti
                re[a] += tr; im[a] += ti
            }
        }
        len <<= 1
    }
    s.realp[0] = Float(2 * re[0]); s.imagp[0] = Float(2 * re[half])
    for k in 1..<half { s.realp[k] = Float(2 * re[k]); s.imagp[k] = Float(2 * im[k]) }
}
public func vDSP_zvmags(_ a: UnsafePointer<DSPSplitComplex>, _ ia: vDSP_Stride, _ c: UnsafeMutablePointer<Float>,
                        _ ic: vDSP_Stride, _ n: vDSP_Length) {
    let s = a.pointee
    for i in 0..<Int(n) { c[i * ic] = s.realp[i * ia] * s.realp[i * ia] + s.imagp[i * ia] * s.imagp[i * ia] }
}

public enum vDSP {
    public enum WindowSequence { case hanningDenormalized }
    public static func window<T: BinaryFloatingPoint>(ofType: T.Type, usingSequence: WindowSequence,
                                                       count: Int, isHalfWindow: Bool) -> [T] {
        (0..<count).map { T(0.5 * (1 - cos(2 * Double.pi * Double($0) / Double(count)))) }
    }
}
