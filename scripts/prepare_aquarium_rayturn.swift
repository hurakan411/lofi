import Foundation
import CoreGraphics
import ImageIO
import Vision
import CoreVideo

let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v6")
let width=256,height=256,space=CGColorSpaceCreateDeviceRGB(),info=CGImageAlphaInfo.premultipliedLast.rawValue
func image(_ p:[UInt8])->CGImage {CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:info),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!}
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("ray-turn-poses.png") as CFURL,nil)!
let atlas=CGImageSourceCreateImageAtIndex(src,0,nil)!
let anchorX:[Double]=[220,213,204,194,183,181,181,174,165,157,150,146]
var cells:[[UInt8]]=[]
for j in 0..<12 {
 let cw=Double(atlas.width)/4,ch=Double(atlas.height)/3
 let crop=atlas.cropping(to:CGRect(x:Double(j%4)*cw,y:Double(j/4)*ch,width:cw,height:ch))!
 let scale=0.62,ax=anchorX[j]*cw/362,ay=200*ch/362
 var p=[UInt8](repeating:0,count:width*height*4)
 p.withUnsafeMutableBytes {b in
  let ctx=CGContext(data:b.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:info)!
  ctx.interpolationQuality = .high
  ctx.draw(crop,in:CGRect(x:128-ax*scale,y:Double(height)-128-(ch-ay)*scale,width:cw*scale,height:ch*scale))
 }
 for k in 0..<width*height {let i=k*4;if p[i+3]<16 {for c in 0..<4{p[i+c]=0}}}
 cells.append(p)
 try Data(p).write(to:folder.appendingPathComponent("rayturn-\(j).rgba"))
}
func flow(_ a:[UInt8],_ b:[UInt8]) throws ->[Float] {
 let req=VNGenerateOpticalFlowRequest(targetedCGImage:image(b),options:[:]);req.revision=VNGenerateOpticalFlowRequestRevision1
 req.computationAccuracy = .high;req.outputPixelFormat=kCVPixelFormatType_TwoComponent32Float;req.usesCPUOnly=true
 try VNImageRequestHandler(cgImage:image(a),options:[:]).perform([req])
 let buffer=req.results!.first!.pixelBuffer
 CVPixelBufferLockBaseAddress(buffer,.readOnly);defer{CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
 let pointer=CVPixelBufferGetBaseAddress(buffer)!,stride=CVPixelBufferGetBytesPerRow(buffer)
 var p=[Float](repeating:0,count:width*height*2)
 for y in 0..<height {let row=pointer.advanced(by:y*stride).assumingMemoryBound(to:Float.self)
  for x in 0..<width {p[(y*width+x)*2]=max(-64,min(64,row[x*2]));p[(y*width+x)*2+1]=max(-64,min(64,row[x*2+1]))}
 }
 return p
}
for a in 0..<11 {for (u,v) in [(a,a+1),(a+1,a)] {
 let p=try autoreleasepool{try flow(cells[u],cells[v])}
 try p.withUnsafeBytes{try Data($0).write(to:folder.appendingPathComponent("rayturn-flow-\(u)-\(v).f32"))}
 print("Prepared U-turn pose \(u) -> \(v)");fflush(stdout)
}}
print("12 registered ray poses and 22 motion fields ready")
