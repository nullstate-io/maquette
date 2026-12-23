import XCTest
@testable import ViewerApp

final class EaseTests: XCTestCase {
    private func run(_ e: inout Ease, _ n: Int, _ ms: Double) { for _ in 0..<n { e.note(ms / 1000) } }

    /// An idle GPU slows its clock, so 13 ms inside a 16.7 ms beat is no reason to blur the picture.
    func testFramesThatFitTheBeatStayFullSize() { var e = Ease(); run(&e, 600, 13.5); XCTAssertEqual(e.size, 1) }

    func testLateFramesShrinkAndComeBack() {
        var e = Ease(); run(&e, 40, 24); XCTAssertEqual(e.size, 0.55)
        run(&e, 2000, 10); XCTAssertEqual(e.size, 1, "a clock-bound 10 ms must not keep the picture small for good")
    }

    /// When full size keeps failing it is tried less and less often, so the picture doesn't pump.
    func testFailedTriesGetRarer() {
        var e = Ease(), changes = 0, was = e.size
        for _ in 0..<7200 { e.note(e.size == 1 ? 0.022 : 0.010); if e.size != was { changes += 1; was = e.size } }
        XCTAssertLessThan(changes, 16)
    }
}
