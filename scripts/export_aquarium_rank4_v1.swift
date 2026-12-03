import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Rank four is a mask of the approved rank-five master, not a regenerated scene.
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night")
let master=root.appendingPathComponent("rank-5-v8/rank-5-aquarium-v8.gif")
let output=root.appendingPathComponent("rank-4-v1")
let source=CGImageSourceCreateWithURL(master as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary)!
let w=576,h=1120,frames=CGImageSourceGetCount(source)
precondition(frames==800)
let space=CGColorSpaceCreateDeviceRGB(),bitmap=CGImageAlphaInfo.premultipliedLast.rawValue
func clamp(_ x:Double)->Double{max(0,min(1,x))}
func smooth(_ x:Double)->Double{let q=clamp(x);return q*q*(3-2*q)}
func reveal(_ x:Double,_ y:Double)->Double {
 let desk=hypot((x-110)/195,(y-1022)/219)
 let penguin=hypot((x-278)/66,(y-1055)/76)
 let a=1-smooth((desk-0.86)/0.18),b=1-smooth((penguin-0.83)/0.22)
 let equipment=hypot((x-490)/180,(y-1030)/260)
 let c=1-smooth((equipment-0.88)/0.16)
 let connection=hypot((x-302)/159,(y-1057)/213)
 let d=1-smooth((connection-0.87)/0.18)
 let smallTank=hypot((x-65)/176,(y-773)/222)
 let e=1-smooth((smallTank-0.88)/0.17)
 let foreground=smooth((y-540)/35)
 return max(max(a,b),max(max(c,d),max(e,foreground)))
}
let mask=(0..<w*h).map{reveal(Double($0%w),Double($0/w))}
func frame(_ index:Int)->[UInt8] {
 let im=CGImageSourceCreateImageAtIndex(source,index,[kCGImageSourceShouldCache:false] as CFDictionary)!
 var pixels=[UInt8](repeating:0,count:w*h*4)
 pixels.withUnsafeMutableBytes {b in let ctx=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:bitmap)!;ctx.draw(im,in:CGRect(x:0,y:0,width:w,height:h))}
 for k in mask.indices {let i=k*4,a=mask[k];for c in 0..<3 {pixels[i+c]=UInt8((Double(pixels[i+c])*a).rounded())};pixels[i+3]=255}
 return pixels
}
func png(_ pixels:[UInt8],_ name:String){
 let im=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:bitmap),provider:CGDataProvider(data:Data(pixels) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
 let destination=CGImageDestinationCreateWithURL(output.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(destination,im,nil);precondition(CGImageDestinationFinalize(destination))
}
if CommandLine.arguments.contains("--preview") {for index in [0,80,135,215] {png(frame(index),"preview-\(index).png")};print("Rank-four mask previews ready");exit(0)}

// Retain the master's entire global color table. One rare blue-gray shade is merged with its nearest neighbor to make room for efficient delta transparency.
let masterData=[UInt8](try Data(contentsOf:master))
precondition(String(bytes:masterData[0..<6],encoding:.ascii)=="GIF89a" && masterData[10]&0x80 != 0)
let paletteCount=1<<((Int(masterData[10])&7)+1)
precondition(paletteCount==256)
let palette=(0..<256).map{j in (0..<3).map{c in Int(masterData[13+j*3+c])}}
precondition(palette[0]==[0,0,0])
var exact:[Int:UInt8]=[:]
for j in 0..<256 {let rgb=palette[j];exact[(rgb[0]<<16)|(rgb[1]<<8)|rgb[2]]=UInt8(j)}
var cache=[Int](repeating:-1,count:32768)
func color(_ r:UInt8,_ g:UInt8,_ b:UInt8)->UInt8 {
 let exactKey=(Int(r)<<16)|(Int(g)<<8)|Int(b)
 if let index=exact[exactKey] {return index}
 let key=(Int(r)>>3)<<10 | (Int(g)>>3)<<5 | (Int(b)>>3)
 if cache[key]>=0{return UInt8(cache[key])}
 let rr=Int(r),gg=Int(g),bb=Int(b)
 var best=0,distance=Int.max
 for j in 0..<256 {let dr=palette[j][0]-rr,dg=palette[j][1]-gg,db=palette[j][2]-bb,d=dr*dr*2+dg*dg*3+db*db*2;if d<distance{distance=d;best=j}}
 cache[key]=best;return UInt8(best)
}
func lzw(_ bytes:[UInt8])->[UInt8] {
 var out:[UInt8]=[],acc=0,bits=0
 func emit(_ code:Int){acc |= code<<bits;bits+=9;while bits>=8{out.append(UInt8(acc&255));acc >>= 8;bits-=8}}
 var table:[Int:Int]=[:],next=258,prefix=Int(bytes[0]);emit(256)
 for value in bytes.dropFirst(){let b=Int(value),key=(prefix<<8)|b;if let code=table[key]{prefix=code}else{emit(prefix);table[key]=next;next+=1;prefix=b;if next>=500{emit(256);table.removeAll(keepingCapacity:true);next=258}}}
 emit(prefix);emit(257);if bits>0{out.append(UInt8(acc&255))};return out
}
var gif=Data("GIF89a".utf8)
func byte(_ x:Int){gif.append(UInt8(x))}
func word(_ x:Int){byte(x&255);byte((x>>8)&255)}
word(w);word(h);byte(0xF7);byte(0);byte(0)
for rgb in palette {for component in rgb {byte(component)}}
gif.append(contentsOf:[0x21,0xFF,11]);gif.append(Data("NETSCAPE2.0".utf8));gif.append(contentsOf:[3,1,0,0,0])
var previous=[UInt8](repeating:0,count:w*h)
for index in 0..<frames {
 let pixels=frame(index)
 var indices=[UInt8](repeating:0,count:w*h)
 var minX=w,minY=h,maxX=0,maxY=0
 for k in 0..<w*h {
  let i=k*4,raw=color(pixels[i],pixels[i+1],pixels[i+2]),v:UInt8=raw==160 ? 101:raw;indices[k]=v
  if index==0 || v != previous[k] {let x=k%w,y=k/w;minX=min(minX,x);maxX=max(maxX,x);minY=min(minY,y);maxY=max(maxY,y)}
 }
 if minX>w-1 {minX=0;maxX=0;minY=0;maxY=0}
 let width=maxX-minX+1,height=maxY-minY+1
 var rectangle=[UInt8]();rectangle.reserveCapacity(width*height)
 let used=Set(indices)
 let free=(0..<256).map{UInt8($0)}.first{!used.contains($0)}
 let transparentIndex=free ?? 0
 let delta=index>0 && free != nil
 for y in minY...maxY {for x in minX...maxX {let k=y*w+x;rectangle.append(delta && indices[k]==previous[k] ? transparentIndex:indices[k])}}
 // The transparency slot is selected using exhaustive palette preflight.
 // Use it only for unchanged pixels; changing black pixels remain opaque black.
 gif.append(contentsOf:[0x21,0xF9,4,UInt8(delta ? 5:4),5,0,transparentIndex,0,0x2C]);word(minX);word(minY);word(width);word(height);byte(0);byte(8)
 let bytes=lzw(rectangle)
 for start in stride(from:0,to:bytes.count,by:255){let end=min(start+255,bytes.count);byte(end-start);gif.append(contentsOf:bytes[start..<end])};byte(0)
 previous=indices
 if index%100==0 {print("Rank four: \(index)/\(frames)");fflush(stdout)}
}
byte(0x3B)
try gif.write(to:output.appendingPathComponent("rank-4-aquarium-v1.gif"))
png(frame(0),"rank-4-preview.png")
let notes:[String:Any]=["world":"閉館後の水族館","rank":4,"version":1,"sourceMaster":"../rank-5-v8/rank-5-aquarium-v8.gif","output":"rank-4-aquarium-v1.gif","renderer":"scripts/export_aquarium_rank4_v1.swift","canvas":[w,h],"fps":20,"frames":frames,"durationSeconds":40,"mode":"Native Swift masking of the approved GIF; no new image generation.","reveal":"Lower-left keeper, desk, lamp, chair, sample bottle and penguin, plus lower-right enclosed filtration pump, flow tube, pipes and storage shelving. Reveal the right jellyfish tank and the whole corridor, connecting all foreground areas. The rear giant tank remains concealed above a softly feathered boundary. The remaining world is pure opaque black, with softly feathered boundaries.","motion":["approved writing-only hand motion","coffee steam","irregular lamp light","loose hair tips","sample bottle bubbles","penguin flippers, torso and head","filtration flow-tube bubbles and indicator light","left aquarium fish and bubbles","right jellyfish pulsation and drifting","corridor water reflections"],"preserved":["master-frame timing","master canvas coordinates","master global palette","master RGB colors with one rare blue-gray shade merged: [63,116,146] to [68,116,148] (5806 pixels across 800 frames)","corrected desk shadow","penguin body motion"],"bytes":gif.count,"deltaEncoding":"Use a verified unused palette slot chosen per frame, with opaque fallback for transparent unchanged pixels within changed rectangles."]
try JSONSerialization.data(withJSONObject:notes,options:[.prettyPrinted,.sortedKeys]).write(to:output.appendingPathComponent("animation-notes.json"))
print("Saved rank four: \(frames) frames / 40 sec / \(gif.count) bytes")
