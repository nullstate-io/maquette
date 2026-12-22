import ModelCore
import simd

/// Everything a picture depends on besides the model's own state.
public struct Frame {
    public enum Background { case look, clear }
    public var camera = Camera(), look = Look.all[0], exposure: Float = 0          // in stops
    public var floor = true, lamp = true, detail: Float = 0.8, background = Background.look, outline = true
    public var flash: Float = 0                                                    // 0...1 muzzle flash
    public var sample = -1                                                         // -1 live; 0... averaging a still picture
    public init() {}
}
