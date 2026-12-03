import AVFoundation

enum CameraAuthorization {
    // Only an undecided permission needs an asynchronous system request.
    // Existing grants still pass through AVFoundation's authorization check.
    static func video(
        status:AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for:.video),
        request:(@escaping (Bool)->Void)->Void = {AVCaptureDevice.requestAccess(for:.video,completionHandler:$0)},
        completion:@escaping (Bool)->Void
    ) {
        switch status {
        case .authorized: completion(true)
        case .notDetermined: request(completion)
        case .denied,.restricted: completion(false)
        @unknown default: completion(false)
        }
    }
}
