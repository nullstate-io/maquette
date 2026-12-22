import Foundation
import Metal
import ModelCore

/// Compiles the shaders and keeps every pipeline state.
struct Pipelines {
    let library: MTLLibrary
    let deform, envBase, envFilter, envDiffuse, table, occlusion, blur, accumulate, bloomDown, bloomUp: MTLComputePipelineState
    let shadowSolid, shadowCut, prepassSolid, prepassCut, prepassFloor, mesh, meshBlend, floor, beam, flash, final, finalAlpha: MTLRenderPipelineState
    static let samples = 4, hdr = MTLPixelFormat.rgba16Float

    static func source() throws -> String {
        let places = [Bundle.main.resourceURL?.appendingPathComponent("Shaders")].compactMap { $0 }.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard let dir = places.first ?? Bundle.module.url(forResource: "Shaders", withExtension: nil) else { throw LoadError.unreadable("the shaders are missing from the app") }
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".metal") }.sorted()
        return try files.map { "#line 1 \"\($0)\"\n" + (try String(contentsOf: dir.appendingPathComponent($0), encoding: .utf8)) }.joined(separator: "\n")
    }

    init(_ d: MTLDevice) throws {
        let o = MTLCompileOptions(); o.mathMode = .relaxed; o.languageVersion = .version3_2
        let lib = try d.makeLibrary(source: try Self.source(), options: o); library = lib
        func fn(_ n: String) throws -> MTLFunction { guard let f = lib.makeFunction(name: n) else { throw LoadError.unreadable("shader \(n) is missing") }; return f }
        func compute(_ n: String) throws -> MTLComputePipelineState { try d.makeComputePipelineState(function: fn(n)) }
        func render(_ v: String, _ f: String?, _ colors: [MTLPixelFormat], samples: Int = 1, depth: Bool = true, blend: (MTLBlendFactor, MTLBlendFactor, MTLBlendFactor)? = nil) throws -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = try fn(v); p.fragmentFunction = try f.map(fn); p.rasterSampleCount = samples; p.label = f ?? v
            for (i, c) in colors.enumerated() { let a = p.colorAttachments[i]!; a.pixelFormat = c; if let blend { a.isBlendingEnabled = true; a.sourceRGBBlendFactor = blend.0; a.sourceAlphaBlendFactor = blend.1; a.destinationRGBBlendFactor = blend.2; a.destinationAlphaBlendFactor = blend.2 } }
            if depth { p.depthAttachmentPixelFormat = .depth32Float }
            return try d.makeRenderPipelineState(descriptor: p)
        }
        deform = try compute("deform"); envBase = try compute("envBase"); envFilter = try compute("envFilter"); envDiffuse = try compute("envDiffuse"); table = try compute("brdfTable")
        occlusion = try compute("occlusion"); blur = try compute("occlusionBlur"); accumulate = try compute("accumulate"); bloomDown = try compute("bloomDown"); bloomUp = try compute("bloomUp")
        let pre: [MTLPixelFormat] = [.rgba8Snorm, .r32Uint], n = Self.samples, over: (MTLBlendFactor, MTLBlendFactor, MTLBlendFactor) = (.one, .one, .oneMinusSourceAlpha), add: (MTLBlendFactor, MTLBlendFactor, MTLBlendFactor) = (.one, .zero, .one)
        shadowSolid = try render("shadowVertex", nil, []); shadowCut = try render("shadowVertex", "shadowFragment", [])
        prepassSolid = try render("meshVertex", "prepassSolid", pre); prepassCut = try render("meshVertex", "prepassFragment", pre); prepassFloor = try render("floorVertex", "floorPrepass", pre)
        mesh = try render("meshVertex", "meshFragmentOpaque", [Self.hdr], samples: n); meshBlend = try render("meshVertex", "meshFragment", [Self.hdr], samples: n, blend: over)
        floor = try render("floorVertex", "floorFragment", [Self.hdr], samples: n, blend: over); beam = try render("beamVertex", "beamFragment", [Self.hdr], samples: n, blend: add); flash = try render("flashVertex", "flashFragment", [Self.hdr], samples: n, blend: add)
        final = try render("quadVertex", "finalFragment", [.bgra8Unorm], depth: false); finalAlpha = final
    }
}
