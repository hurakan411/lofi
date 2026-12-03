import Foundation
import CoreGraphics
import ImageIO
import Vision
import CoreVideo

let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v2")
let side=224,space=CGColorSpaceCreateDeviceRGB(),info=CGImageAlphaInfo.premultipliedLast.rawValue
func image(_ p:[UInt8])->CGImage {CGImage(width:side,height:side,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:side*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:info),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!}
func sheet(_ name:String)->[[UInt8]] {
 let s=CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL,nil)!,im=CGImageSourceCreateImageAtIndex(s,0,nil)!
 var cells:[[UInt8]]=[]
 for j in 0..<8 {
  let r=CGRect(x:Double(j%4)*Double(im.width)/4,y:Double(j/4)*Double(im.height)/2,width:Double(im.width)/4,height:Double(im.height)/2)
  let crop=im.cropping(to:r)!
  var p=[UInt8](repeating:0,count:side*side*4)
  p.withUnsafeMutableBytes {b in let c=CGContext(data:b.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:space,bitmapInfo:info)!
   c.interpolationQuality = .high;c.draw(crop,in:CGRect(x:0,y:0,width:side,height:side))}
  // Discard only nearly invisible edge pixels. Keep premultiplied alpha throughout interpolation.
  for k in 0..<side*side {let i=k*4;if p[i+3]<12 {p[i]=0;p[i+1]=0;p[i+2]=0;p[i+3]=0}}
  cells.append(p)
 }
 return cells
}
func flow(_ a:[UInt8],_ b:[UInt8]) throws -> [Float] {
 let request=VNGenerateOpticalFlowRequest(targetedCGImage:image(b),options:[:])
 request.revision=VNGenerateOpticalFlowRequestRevision1
 request.computationAccuracy = .high
 request.outputPixelFormat=kCVPixelFormatType_TwoComponent32Float
 request.usesCPUOnly=true
 let handler=VNImageRequestHandler(cgImage:image(a),options:[:]);try handler.perform([request])
 let buffer=request.results!.first!.pixelBuffer
 CVPixelBufferLockBaseAddress(buffer,.readOnly);defer{CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
 let base=CVPixelBufferGetBaseAddress(buffer)!,stride=CVPixelBufferGetBytesPerRow(buffer)
 var result=[Float](repeating:0,count:side*side*2)
 for y in 0..<side {let row=base.advanced(by:y*stride).assumingMemoryBound(to:Float.self)
  for x in 0..<side {result[(y*side+x)*2]=max(-50,min(50,row[x*2]));result[(y*side+x)*2+1]=max(-50,min(50,row[x*2+1]))}
 };return result
}
let keeper=sheet("keeper-poses.png"),ray=sheet("ray-poses.png"),fish=sheet("fish-sprites.png")
for (label,cells) in [("keeper",keeper),("ray",ray),("fish",fish)] {
 for j in cells.indices {try Data(cells[j]).write(to:folder.appendingPathComponent("\(label)-\(j).rgba"))}
}
// Determine the native flow convention using a known ten-pixel translation.
var testA=[UInt8](repeating:0,count:side*side*4),testB=testA
for y in 60..<115 {for x in 60..<105 {for c in 0..<4 {testA[(y*side+x)*4+c]=255;testB[(y*side+x+10)*4+c]=255}}}
let test=try flow(testA,testB)
print("Flow translation probe: \(test[(85*side+80)*2]), \(test[(85*side+80)*2+1])")
let pairs=[(0,1),(1,0),(0,2),(1,2),(2,3),(3,4),(4,5),(5,6),(6,0),(0,7),(7,0)]
for (label,cells,links) in [("keeper",keeper,pairs),("ray",ray,(0..<8).map{($0,($0+1)%8)})] {
 for (a,b) in links {
  for (u,v) in [(a,b),(b,a)] {
   let url=folder.appendingPathComponent("\(label)-flow-\(u)-\(v).f32")
   if FileManager.default.fileExists(atPath:url.path) {continue}
   let f=try autoreleasepool {try flow(cells[u],cells[v])}
   try f.withUnsafeBytes {try Data($0).write(to:url)}
   print("Prepared \(label) \(u) -> \(v)");fflush(stdout)
  }
 }
}
print("Motion atlas preparation complete")
