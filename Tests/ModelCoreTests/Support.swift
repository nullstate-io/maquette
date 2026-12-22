import Fixtures
import Foundation
import ModelCore
import XCTest

enum Sample {
    static let figure = try! GLTFLoader.load(TestFigure.data(detail: 6, textureSize: 32))
    static func scene() -> ModelScene { ModelScene(figure) }
    static func data(_ name: String) -> Data? { Bundle.module.url(forResource: "Data/" + name, withExtension: nil).flatMap { try? Data(contentsOf: $0) } }
    /// A model with nothing but the joints of a rig.json, in the file's own tree: enough to test the rig by itself.
    static func skeleton(_ rig: JSON) throws -> ModelAsset {
        let w = GLBWriter(); var at: [String: Int] = [:], pos: [String: V3] = [:]
        for j in rig["joints"].list { let n = j["name"].string!, p = j["pivot"].v3!.fromPythonAxes, par = j["parent"].string; at[n] = w.node(n, parent: par.map { at[$0]! }, at: p - (par.map { pos[$0]! } ?? V3())); pos[n] = p }
        w.meshes = [["primitives": [["attributes": ["POSITION": w.vectors([V3(), V3(1, 0, 0), V3(0, 1, 0)])]]]]]; _ = w.node("tri", ["mesh": 0])
        w.nodes[0]["extras"] = ["setpiece": ["rig": rig.raw!]]
        return try GLTFLoader.load(w.data())
    }
}

func XCTAssertClose(_ a: V3, _ b: V3, _ e: Float, _ m: String = "", file: StaticString = #filePath, line: UInt = #line) { XCTAssertLessThan((a - b).length, e, "\(a) vs \(b) \(m)", file: file, line: line) }
