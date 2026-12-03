import Foundation

@main struct HandTests {
    static func main() {
        var gesture=HandGesture()
        let open=[HandPoint(x:0.35,y:0.6),HandPoint(x:0.6,y:0.6),HandPoint(x:0.5,y:0.2),HandPoint(x:0.5,y:0.4),HandPoint(x:0.65,y:0.35)]
        var closed=open; closed[0]=HandPoint(x:0.5,y:0.6); closed[1]=HandPoint(x:0.52,y:0.6)
        func result(_ t:Double,_ p:[HandPoint],_ mirror:Bool=false)->HandObservation { gesture.update(time:t,points:p,aspect:1.5,mirror:mirror) }
        assert(result(0,open).phase=="open")
        assert(result(70,closed).phase=="closing")
        assert(result(140,closed).phase=="closing")
        let aim=result(210,closed); assert(aim.phase=="pinched" && aim.target[0]>0 && aim.target[1]>0 && aim.target[2]==1)
        assert(result(280,closed,true).target[0]<0)
        assert(result(350,open).phase=="open") // Release is immediate, no debounce.
        assert(result(420,closed).phase=="closing")
        assert(result(510,closed).phase=="pinched")
        assert(result(800,closed).phase=="closing") // Frame gap clears latch.
        var uncertain=open; uncertain[0].confidence=0.1
        assert(result(850,uncertain).phase=="lost")
        assert(result(920,closed).phase=="closing")
        assert(result(990,[]).phase=="lost")
        var invalid=open; invalid[0].x = .nan
        assert(result(1060,invalid).phase=="lost")
        let far=Array(repeating:HandPoint(x:0.5,y:0.5),count:5)
        assert(result(1130,far).phase=="lost")
        print("PASS: synthetic hand landmarks — pinch debounce, immediate release, mirror mapping, forward virtual target, frame gaps, low confidence, missing hand and invalid geometry")
    }
}
