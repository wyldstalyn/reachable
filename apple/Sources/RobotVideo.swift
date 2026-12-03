import SwiftUI
import UIKit

struct RobotFrame:Decodable {
    let source:String, state:String
    let sequence:Int, ageMs:Double
    let jpeg:String?
    let motors:Bool, audio:Bool, recording:Bool
    func image(after previous:Int)->UIImage? {
        guard ["reachy-camera","synthetic-fixture"].contains(source),state=="live",sequence>previous,
              ageMs>=0,ageMs<=1500,!motors,!audio,!recording,let jpeg=jpeg,jpeg.count<=2_700_000,
              let data=Data(base64Encoded:jpeg),let image=UIImage(data:data) else{return nil}
        return image
    }
}

@MainActor final class RobotVideo:ObservableObject {
    @Published var address="http://reachable.local:8766"
    @Published var token=""
    @Published var image:UIImage?
    @Published var status="Robot video off"
    @Published var source=""
    private var task:Task<Void,Never>?
    private var session:URLSession?
    // Only local IPv4, localhost, or mDNS hostnames. No arbitrary remote URL.
    static func endpoint(_ text:String)->URL? {
        guard let url=URL(string:text),url.scheme=="http",let host=url.host?.lowercased(),url.user==nil,url.password==nil,url.query==nil,url.fragment==nil,url.path.isEmpty || url.path=="/" else{return nil}
        let parts=host.split(separator:".").compactMap{Int($0)}
        let localIP=parts.count==4 && parts.allSatisfy{(0...255).contains($0)} && (parts[0]==10 || parts[0]==127 || (parts[0]==192 && parts[1]==168) || (parts[0]==172 && (16...31).contains(parts[1])))
        guard host=="localhost" || host.hasSuffix(".local") || localIP else{return nil}
        return url.appendingPathComponent("frame")
    }
    func stop() {task?.cancel();task=nil;session?.invalidateAndCancel();session=nil;image=nil;source="";status="Robot video off"}
    func start() {
        stop()
        guard let url=Self.endpoint(address),!token.isEmpty else {status="Enter a local relay address and session token";return}
        let config=URLSessionConfiguration.ephemeral
        config.urlCache=nil;config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest=2;config.timeoutIntervalForResource=2
        let session=URLSession(configuration:config,delegate:NoVideoRedirect(),delegateQueue:nil)
        self.session=session
        var request=URLRequest(url:url);request.setValue("Bearer \(token)",forHTTPHeaderField:"Authorization")
        status="Connecting to receive-only video…"
        task=Task {
            var sequence = -1
            while !Task.isCancelled {
                do {
                    let requestStarted=ProcessInfo.processInfo.systemUptime
                    let (data,response)=try await session.data(for:request)
                    guard !Task.isCancelled else{return}
                    guard let http=response as? HTTPURLResponse,http.statusCode==200,data.count<=2_800_000 else {throw URLError(.badServerResponse)}
                    let frame=try JSONDecoder().decode(RobotFrame.self,from:data)
                    guard frame.ageMs + (ProcessInfo.processInfo.systemUptime-requestStarted)*1000 <= 1500 else {image=nil;status="STALE robot video · not live";try await Task.sleep(nanoseconds:250_000_000);continue}
                    if frame.sequence==sequence && frame.state=="live" && frame.ageMs<=1500 && frame.ageMs>=0 && !frame.motors && !frame.audio && !frame.recording && frame.source==source {
                        try await Task.sleep(nanoseconds:250_000_000);continue
                    }
                    guard let next=frame.image(after:sequence) else {image=nil;status="STALE / invalid robot video · not live";try await Task.sleep(nanoseconds:250_000_000);continue}
                    sequence=frame.sequence;image=next;source=frame.source
                    status=source=="synthetic-fixture" ? "SYNTHETIC video fixture · not robot footage" : "LIVE Reachy camera · receive only · motors off"
                } catch {
                    guard !Task.isCancelled else{return}
                    image=nil;status="Robot video unavailable · check relay, token and local network"
                }
                try? await Task.sleep(nanoseconds:250_000_000)
            }
        }
    }
}
private final class NoVideoRedirect:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping(URLRequest?)->Void) {completionHandler(nil)}
}
