import Foundation
import simd

// Deproject a confident depth sample into the displayed operator-camera frame.
// This does not register that camera frame to a remote robot or room.
enum DepthProjection {
    static func target(uv:SIMD2<Float>,depth:Float,confidence:UInt8,intrinsics k:simd_float3x3,imageSize:SIMD2<Float>,camera:simd_float4x4,view:simd_float4x4)->[Double]? {
        guard uv.x.isFinite,uv.y.isFinite,(0...1).contains(uv.x),(0...1).contains(uv.y),depth.isFinite,(0.15...3).contains(depth),confidence>=1,k[0][0]>0,k[1][1]>0,imageSize.x>0,imageSize.y>0 else{return nil}
        let pixel=uv*imageSize
        let p=SIMD4<Float>((pixel.x-k[2][0])*depth/k[0][0],-(pixel.y-k[2][1])*depth/k[1][1],-depth,1)
        let q=view*camera*p, result=SIMD3(q.x,q.y,-q.z)
        guard result.x.isFinite,result.y.isFinite,result.z.isFinite,result.z>=0.05,simd_length(result)<=10 else{return nil}
        return [Double(result.x),Double(result.y),Double(result.z)]
    }
}
