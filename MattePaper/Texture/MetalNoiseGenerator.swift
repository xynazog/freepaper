import Metal
import CoreGraphics
import Foundation

/// Mirrors the Metal `NoiseParams` struct (same field order & sizes).
struct NoiseParams {
    var baseFreq: UInt32
    var octaves: UInt32
    var lacunarity: UInt32
    var persistence: Float
    var seed: UInt32
    var turbulence: UInt32   // 0 = fractalNoise, 1 = turbulence (ridged)
    var amplitude: Float
    var bias: Float
}

/// Mirrors the Metal `LineParams` struct.
struct LineParams {
    var spacing: UInt32
    var thickness: UInt32
    var darkness: Float
    var horizontal: UInt32
}

/// Runs the Metal fractal-noise / ruled-lines compute kernels and returns a
/// tileable grayscale `CGImage`. One generator is shared process-wide.
///
/// This is the feTurbulence-style engine powering Milestone 2's textures. It's a
/// pure compute pass (no animation), invoked once per texture and then cached by
/// `TextureCache`, so it doesn't affect idle CPU.
final class MetalNoiseGenerator {

    /// `nil` only on the rare machine with no Metal device / library — callers
    /// fall back to a Core Image noise so the app still works.
    static let shared: MetalNoiseGenerator? = MetalNoiseGenerator()

    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let noisePipeline: MTLComputePipelineState
    private let linesPipeline: MTLComputePipelineState

    private init?() {
        // Compile the shader from source at runtime via the Metal driver's
        // compiler. This avoids requiring Xcode's separately-downloaded offline
        // Metal toolchain — the kernels are still real, GPU-compiled Metal.
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.shaderSource, options: nil),
              let noiseFn = library.makeFunction(name: "fractalNoiseKernel"),
              let linesFn = library.makeFunction(name: "ruledLinesKernel"),
              let noisePipeline = try? device.makeComputePipelineState(function: noiseFn),
              let linesPipeline = try? device.makeComputePipelineState(function: linesFn) else {
            return nil
        }
        self.device = device
        self.queue = queue
        self.noisePipeline = noisePipeline
        self.linesPipeline = linesPipeline
    }

    /// Generate a square fBm noise tile.
    func makeNoise(size: Int, params: NoiseParams) -> CGImage? {
        var params = params
        return run(pipeline: noisePipeline, size: size,
                   bytes: &params, length: MemoryLayout<NoiseParams>.stride)
    }

    /// Generate a square ruled-lines tile.
    func makeRuling(size: Int, params: LineParams) -> CGImage? {
        var params = params
        return run(pipeline: linesPipeline, size: size,
                   bytes: &params, length: MemoryLayout<LineParams>.stride)
    }

    // MARK: - Internals

    private func run(pipeline: MTLComputePipelineState, size: Int,
                     bytes: UnsafeRawPointer, length: Int) -> CGImage? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: false)
        descriptor.usage = [.shaderWrite, .shaderRead]
        descriptor.storageMode = .shared

        guard let texture = device.makeTexture(descriptor: descriptor),
              let commandBuffer = queue.makeCommandBuffer(),
              let encoder = commandBuffer.makeComputeCommandEncoder() else {
            return nil
        }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(texture, index: 0)
        encoder.setBytes(bytes, length: length, index: 0)

        let w = pipeline.threadExecutionWidth
        let h = max(pipeline.maxTotalThreadsPerThreadgroup / w, 1)
        let threadsPerGroup = MTLSize(width: w, height: h, depth: 1)
        let groups = MTLSize(width: (size + w - 1) / w,
                             height: (size + h - 1) / h,
                             depth: 1)
        encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()

        return cgImage(from: texture, size: size)
    }

    private func cgImage(from texture: MTLTexture, size: Int) -> CGImage? {
        let bytesPerRow = size * 4
        var data = [UInt8](repeating: 0, count: bytesPerRow * size)
        let region = MTLRegionMake2D(0, 0, size, size)
        data.withUnsafeMutableBytes { ptr in
            texture.getBytes(ptr.baseAddress!, bytesPerRow: bytesPerRow,
                             from: region, mipmapLevel: 0)
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: &data, width: size, height: size,
                                  bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                  space: colorSpace, bitmapInfo: bitmapInfo) else {
            return nil
        }
        return ctx.makeImage()
    }

    // MARK: - Shader source (compiled at runtime)

    /// The fBm and ruled-lines compute kernels. Kept here as the single source
    /// of truth (compiled via `makeLibrary(source:)`). The `NoiseParams` /
    /// `LineParams` layouts mirror the Swift structs above.
    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct NoiseParams {
        uint  baseFreq;
        uint  octaves;
        uint  lacunarity;
        float persistence;
        uint  seed;
        uint  turbulence;
        float amplitude;
        float bias;
    };

    struct LineParams {
        uint  spacing;
        uint  thickness;
        float darkness;
        uint  horizontal;
    };

    static inline uint hash2(uint x, uint y, uint seed) {
        uint h = x * 374761393u + y * 668265263u + seed * 2246822519u;
        h = (h ^ (h >> 13u)) * 1274126177u;
        return h ^ (h >> 16u);
    }

    static inline float latticeValue(int xi, int yi, uint period, uint seed) {
        uint x = uint((xi % int(period) + int(period)) % int(period));
        uint y = uint((yi % int(period) + int(period)) % int(period));
        return float(hash2(x, y, seed) & 0x00ffffffu) / float(0x00ffffff);
    }

    static inline float valueNoise(float2 uv, uint period, uint seed) {
        float2 p = uv * float(period);
        float2 i = floor(p);
        float2 f = fract(p);
        float2 w = f * f * (3.0 - 2.0 * f);
        int xi = int(i.x);
        int yi = int(i.y);
        float a = latticeValue(xi,     yi,     period, seed);
        float b = latticeValue(xi + 1, yi,     period, seed);
        float c = latticeValue(xi,     yi + 1, period, seed);
        float d = latticeValue(xi + 1, yi + 1, period, seed);
        return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
    }

    static inline float fbm(float2 uv, constant NoiseParams &p) {
        float sum = 0.0;
        float amp = 1.0;
        float total = 0.0;
        uint period = max(p.baseFreq, 1u);
        for (uint i = 0u; i < p.octaves; ++i) {
            float n = valueNoise(uv, period, p.seed + i * 101u);
            if (p.turbulence == 1u) { n = fabs(n * 2.0 - 1.0); }
            sum += n * amp;
            total += amp;
            amp *= p.persistence;
            period *= max(p.lacunarity, 1u);
        }
        return (total > 0.0) ? (sum / total) : 0.5;
    }

    kernel void fractalNoiseKernel(texture2d<float, access::write> out [[texture(0)]],
                                   constant NoiseParams &p [[buffer(0)]],
                                   uint2 gid [[thread_position_in_grid]]) {
        uint width = out.get_width();
        uint height = out.get_height();
        if (gid.x >= width || gid.y >= height) { return; }
        float2 uv = (float2(gid) + 0.5) / float2(width, height);
        float n = fbm(uv, p);
        float v = clamp(p.bias + (n - 0.5) * p.amplitude, 0.0, 1.0);
        out.write(float4(v, v, v, 1.0), gid);
    }

    kernel void ruledLinesKernel(texture2d<float, access::write> out [[texture(0)]],
                                 constant LineParams &p [[buffer(0)]],
                                 uint2 gid [[thread_position_in_grid]]) {
        uint width = out.get_width();
        uint height = out.get_height();
        if (gid.x >= width || gid.y >= height) { return; }
        uint coord = (p.horizontal == 1u) ? gid.y : gid.x;
        uint spacing = max(p.spacing, 1u);
        uint m = coord % spacing;
        float dist = float(min(m, spacing - m));
        float halfT = float(p.thickness) * 0.5;
        float line = smoothstep(halfT + 1.0, max(halfT - 0.5, 0.0), dist);
        float v = mix(0.5, p.darkness, line);
        out.write(float4(v, v, v, 1.0), gid);
    }
    """
}

