import AVFoundation

@main struct CameraAuthorizationTests {
    static func main() {
        for status:AVAuthorizationStatus in [.authorized,.denied,.restricted] {
            var result:Bool?
            CameraAuthorization.video(status:status,request:{_ in preconditionFailure("Decided access must not prompt again")}) {result=$0}
            precondition(result == (status == .authorized))
        }
        var pending:((Bool)->Void)?,result:Bool?
        CameraAuthorization.video(status:.notDetermined,request:{pending=$0}) {result=$0}
        precondition(pending != nil && result == nil,"No permission before the system answers")
        pending?(false);precondition(result==false,"Denial stays denied")
        result=nil
        CameraAuthorization.video(status:.notDetermined,request:{$0(true)}) {result=$0}
        precondition(result==true)
        print("PASS: camera grants, denials, restrictions and pending system consent")
    }
}
