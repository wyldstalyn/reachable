import Foundation
import Vision

// Shared detector implementation for live frames and explicit synthetic tests.
enum HandVision {
    static func observe(_ handler:VNImageRequestHandler,time:Double,aspect:Double,mirror:Bool,gesture:inout HandGesture)->HandObservation {
        let request=VNDetectHumanHandPoseRequest(); request.maximumHandCount=2
        var observation=HandObservation.lost(time,"No hand · show one whole hand to the active camera")
        do {
            try handler.perform([request])
            let hands=request.results ?? []
            if hands.count == 1 {
                let names:[VNHumanHandPoseObservation.JointName]=[.thumbTip,.indexTip,.wrist,.indexMCP,.littleMCP]
                let points=try names.map { name -> HandPoint in
                    let p=try hands[0].recognizedPoint(name)
                    return HandPoint(x:p.location.x,y:p.location.y,confidence:Double(p.confidence))
                }
                observation=gesture.update(time:time,points:points,aspect:aspect,mirror:mirror)
            } else {
                gesture.reset()
                if hands.count>1 { observation.message="Two hands detected · use one hand to drive" }
            }
        } catch { gesture.reset(); observation.message="Hand detector unavailable: \(error.localizedDescription)" }
        return observation
    }
}
