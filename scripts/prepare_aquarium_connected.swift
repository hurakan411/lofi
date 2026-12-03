import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let out=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-1-v4")
let cw=256,ch=224,cs=CGColorSpaceCreateDeviceRGB(),bi=CGImageAlphaInfo.premultipliedLast.rawValue
func smooth(_ x:Double)->Double {let v=max(0,min(1,x));return v*v*(3-2*v)}
func image(_ p:[UInt8])->CGImage {CGImage(width:cw,height:ch,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:cw*4,space:cs,bitmapInfo:CGBitmapInfo(rawValue:bi),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!}
func png(_ p:[UInt8],_ name:String){let d=CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!;CGImageDestinationAddImage(d,image(p),nil);assert(CGImageDestinationFinalize(d))}
let source=CGImageSourceCreateWithURL(out.appendingPathComponent("keeper-empty-grip-poses.png") as CFURL,nil)!,atlas=CGImageSourceCreateImageAtIndex(source,0,nil)!
func boundary(_ y:Double)->Double {
 let keys:[(Double,Double)]=[(0,160),(80,151),(96,135),(112,116),(135,104),(170,107),(194,118),(224,147)]
 for j in 0..<(keys.count-1) where y>=keys[j].0 && y<=keys[j+1].0 {let u=(y-keys[j].0)/(keys[j+1].0-keys[j].0);return keys[j].1*(1-u)+keys[j+1].1*u};return 160
}
var full:[[UInt8]]=[]
for j in 0..<12 {
 let rect=CGRect(x:Double(j%4)*Double(atlas.width)/4,y:Double(j/4)*Double(atlas.height)/3,width:Double(atlas.width)/4,height:Double(atlas.height)/3)
 let crop=atlas.cropping(to:rect)!,s=0.59*362/Double(crop.width)
 var p=[UInt8](repeating:0,count:cw*ch*4)
 p.withUnsafeMutableBytes {b in let c=CGContext(data:b.baseAddress,width:cw,height:ch,bitsPerComponent:8,bytesPerRow:cw*4,space:cs,bitmapInfo:bi)!;c.interpolationQuality = .high;c.draw(crop,in:CGRect(x:3,y:Double(ch)-9-Double(crop.height)*s,width:Double(crop.width)*s,height:Double(crop.height)*s))}
 // Alpha under 50 is residual colored fringe, not real artwork.
 for k in 0..<cw*ch {let i=k*4;if p[i+3]<50{for c in 0..<4{p[i+c]=0}}}
 full.append(p)
 try Data(p).write(to:out.appendingPathComponent("full-\(j).rgba"));png(p,"pose-\(j).png")
}
var body=full[0]
for y in 0..<ch {for x in 0..<cw {let a=y<112 ? 1:1-smooth((Double(x)-boundary(Double(y))+1)/4),i=(y*cw+x)*4;for c in 0..<4{body[i+c]=UInt8(Double(body[i+c])*a)}}}
try Data(body).write(to:out.appendingPathComponent("body.rgba"));png(body,"fixed-body.png")
print("Prepared twelve complete connected-arm poses and one fixed body layer")
