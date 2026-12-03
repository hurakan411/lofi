import Foundation
import CoreGraphics
import ImageIO
import Vision
import CoreVideo

let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night")
let folder=root.appendingPathComponent("rank-5-v4"),cw=256,ch=224
let space=CGColorSpaceCreateDeviceRGB(),info=CGImageAlphaInfo.premultipliedLast.rawValue
func image(_ p:[UInt8])->CGImage {CGImage(width:cw,height:ch,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:cw*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:info),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!}
func readImage(_ name:String)->CGImage {let s=CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL,nil)!;return CGImageSourceCreateImageAtIndex(s,0,nil)!}
func pixels(_ im:CGImage,_ width:Int,_ height:Int,_ draw:CGRect?=nil)->[UInt8] {
 var p=[UInt8](repeating:0,count:width*height*4)
 p.withUnsafeMutableBytes {b in let c=CGContext(data:b.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:space,bitmapInfo:info)!
  c.interpolationQuality = .high;c.draw(im,in:draw ?? CGRect(x:0,y:0,width:width,height:height))}
 for k in 0..<width*height {let i=k*4;if p[i+3]<12 {for c in 0..<4{p[i+c]=0}}}
 return p
}
let coffee=readImage("coffee-poses.png")
var cells:[[UInt8]]=[]
for j in 0..<6 {
 let rect=CGRect(x:Double(j%3)*Double(coffee.width)/3,y:Double(j/3)*Double(coffee.height)/2,width:Double(coffee.width)/3,height:Double(coffee.height)/2)
 let crop=coffee.cropping(to:rect)!
 let p=pixels(crop,cw,ch,CGRect(x:0,y:Double(ch)-Double(crop.height)*0.45,width:Double(crop.width)*0.5,height:Double(crop.height)*0.45))
 cells.append(p)
}
let keeper=Array(try Data(contentsOf:root.appendingPathComponent("rank-5-v2/keeper-0.rgba")))
var padded=[UInt8](repeating:0,count:cw*ch*4)
for y in 0..<224 {for x in 0..<224 {for c in 0..<4 {padded[(y*cw+x)*4+c]=keeper[(y*224+x)*4+c]}}}
cells.append(padded)
for j in cells.indices {try Data(cells[j]).write(to:folder.appendingPathComponent("coffee-\(j).rgba"))}
let fish=readImage("ocean-fish.png")
for j in 0..<8 {
 let rect=CGRect(x:Double(j%4)*Double(fish.width)/4,y:Double(j/4)*Double(fish.height)/2,width:Double(fish.width)/4,height:Double(fish.height)/2)
 let p=pixels(fish.cropping(to:rect)!,224,224)
 try Data(p).write(to:folder.appendingPathComponent("ocean-\(j).rgba"))
}
func flow(_ a:[UInt8],_ b:[UInt8]) throws ->[Float] {
 let req=VNGenerateOpticalFlowRequest(targetedCGImage:image(b),options:[:]);req.revision=VNGenerateOpticalFlowRequestRevision1
 req.computationAccuracy = .high;req.outputPixelFormat=kCVPixelFormatType_TwoComponent32Float;req.usesCPUOnly=true
 try VNImageRequestHandler(cgImage:image(a),options:[:]).perform([req])
 let buffer=req.results!.first!.pixelBuffer
 CVPixelBufferLockBaseAddress(buffer,.readOnly);defer{CVPixelBufferUnlockBaseAddress(buffer,.readOnly)}
 let pointer=CVPixelBufferGetBaseAddress(buffer)!,stride=CVPixelBufferGetBytesPerRow(buffer)
 var p=[Float](repeating:0,count:cw*ch*2)
 for y in 0..<ch {let row=pointer.advanced(by:y*stride).assumingMemoryBound(to:Float.self)
  for x in 0..<cw {p[(y*cw+x)*2]=max(-100,min(100,row[x*2]));p[(y*cw+x)*2+1]=max(-100,min(100,row[x*2+1]))}
 };return p
}
for (a,b) in [(6,0),(0,1),(1,2),(2,3),(3,4),(4,5),(5,2)] {
 for (u,v) in [(a,b),(b,a)] {
  let p=try autoreleasepool{try flow(cells[u],cells[v])}
  try p.withUnsafeBytes{try Data($0).write(to:folder.appendingPathComponent("coffee-flow-\(u)-\(v).f32"))}
  print("Prepared coffee \(u) -> \(v)");fflush(stdout)
 }
}
print("Coffee and ocean assets ready")
