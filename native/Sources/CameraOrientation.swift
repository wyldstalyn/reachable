import Foundation

// Use the camera-provided angle, not a fixed portrait assumption. Quarter turns
// keep image/landmark axes aligned without restarting for small horizon drift.
enum CameraOrientation {
    static func quarterTurn(_ degrees:Double)->Double {
        guard degrees.isFinite else{return 0}
        let normalized=degrees.truncatingRemainder(dividingBy:360)
        return ((normalized/90).rounded()*90+360).truncatingRemainder(dividingBy:360)
    }
}
