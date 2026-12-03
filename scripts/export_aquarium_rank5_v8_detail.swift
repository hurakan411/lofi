import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let out=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v8")
let count=800
let source=CGImageSourceCreateWithURL(out.appendingPathComponent("rank-5-aquarium-v8.gif") as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary)!
let cs=CGColorSpaceCreateDeviceRGB(),bi=CGImageAlphaInfo.premultipliedLast.rawValue
struct Raster {let pixels:[UInt8],width:Int,height:Int}
func frame(_ f:Int)->Raster {
 let im=CGImageSourceCreateImageAtIndex(source,f,[kCGImageSourceShouldCache:false] as CFDictionary)!.cropping(to:CGRect(x:0,y:835,width:330,height:285))!
 let w=660,h=570
 var pixels=[UInt8](repeating:0,count:w*h*4)
 pixels.withUnsafeMutableBytes{b in let c=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:cs,bitmapInfo:bi)!;c.interpolationQuality = .none;c.draw(im,in:CGRect(x:0,y:0,width:w,height:h))}
 return .init(pixels:pixels,width:w,height:h)
}
struct Bin {let r:Int,g:Int,b:Int,count:Int}
func encode(_ name:String,_ render:(Int)->Raster) throws ->Int {
 let first=render(0),w=first.width,h=first.height
 var histogram:[Int:Int]=[:]
 for raster in [first,render(215)] {for k in stride(from:0,to:w*h,by:2) {let i=k*4,key=(Int(raster.pixels[i])>>3)<<10 | (Int(raster.pixels[i+1])>>3)<<5 | Int(raster.pixels[i+2])>>3;histogram[key,default:0]+=1}}
 var boxes=[histogram.map {key,count in Bin(r:((key>>10)&31)*8+4,g:((key>>5)&31)*8+4,b:(key&31)*8+4,count:count)}]
 func spread(_ b:[Bin])->(Int,Int) {let ranges=[b.map(\.r).max()!-b.map(\.r).min()!,b.map(\.g).max()!-b.map(\.g).min()!,b.map(\.b).max()!-b.map(\.b).min()!];let axis=ranges.enumerated().max(by:{$0.element<$1.element})!.offset;return(axis,ranges[axis])}
 while boxes.count<254 {
  guard let j=boxes.indices.filter({boxes[$0].count>1}).max(by:{Double(spread(boxes[$0]).1)*sqrt(Double(boxes[$0].reduce(0){$0+$1.count}))<Double(spread(boxes[$1]).1)*sqrt(Double(boxes[$1].reduce(0){$0+$1.count}))}) else{break}
  let axis=spread(boxes[j]).0,ordered=boxes.remove(at:j).sorted{a,b in(axis==0 ? a.r:axis==1 ? a.g:a.b)<(axis==0 ? b.r:axis==1 ? b.g:b.b)}
  let total=ordered.reduce(0){$0+$1.count};var sum=0,cut=1
  for k in 0..<(ordered.count-1){sum+=ordered[k].count;cut=k+1;if sum>=total/2{break}}
  boxes.append(Array(ordered[..<cut]));boxes.append(Array(ordered[cut...]))
 }
 var palette:[[Int]]=[[0,0,0],[0,0,0]]+boxes.map {b in let total=b.reduce(0){$0+$1.count};return[b.reduce(0){$0+$1.r*$1.count}/total,b.reduce(0){$0+$1.g*$1.count}/total,b.reduce(0){$0+$1.b*$1.count}/total]}
 while palette.count<256 {palette.append(palette.last!)}
 var cache=[Int](repeating:-1,count:32768)
 func index(_ r:UInt8,_ g:UInt8,_ b:UInt8)->UInt8 {
  if r==0 && g==0 && b==0{return 1}
  let key=(Int(r)>>3)<<10 | (Int(g)>>3)<<5 | Int(b)>>3
  if cache[key]>=0{return UInt8(cache[key])}
  let rr=((key>>10)&31)*8+4,gg=((key>>5)&31)*8+4,bb=(key&31)*8+4
  var best=1,distance=Int.max
  for j in 1..<256 {let dr=palette[j][0]-rr,dg=palette[j][1]-gg,db=palette[j][2]-bb,d=dr*dr*2+dg*dg*3+db*db*2;if d<distance {distance=d;best=j}}
  cache[key]=best;return UInt8(best)
 }
 func lzw(_ bytes:[UInt8])->[UInt8] {
  var out:[UInt8]=[],acc=0,bits=0
  func emit(_ c:Int){acc |= c<<bits;bits+=9;while bits>=8{out.append(UInt8(acc&255));acc >>= 8;bits-=8}}
  var table:[Int:Int]=[:],next=258,prefix=Int(bytes[0]);emit(256)
  for v in bytes.dropFirst() {let b=Int(v),key=(prefix<<8)|b;if let code=table[key]{prefix=code}else{emit(prefix);table[key]=next;next+=1;prefix=b;if next>=500{emit(256);table.removeAll(keepingCapacity:true);next=258}}}
  emit(prefix);emit(257);if bits>0{out.append(UInt8(acc&255))};return out
 }
 var gif=Data("GIF89a".utf8)
 func byte(_ x:Int){gif.append(UInt8(x))};func word(_ x:Int){byte(x&255);byte((x>>8)&255)}
 word(w);word(h);byte(0xF7);byte(0);byte(0);for c in palette {for v in c{byte(v)}}
 gif.append(contentsOf:[0x21,0xFF,11]);gif.append(Data("NETSCAPE2.0".utf8));gif.append(contentsOf:[3,1,0,0,0])
 var previous=[UInt8](repeating:0,count:w*h)
 for f in 0..<count {
  let p=render(f);var indices=[UInt8]();indices.reserveCapacity(w*h)
  for k in 0..<w*h {let i=k*4,v=index(p.pixels[i],p.pixels[i+1],p.pixels[i+2]);indices.append(f>0 && previous[k]==v ? 0:v);previous[k]=v}
  gif.append(contentsOf:[0x21,0xF9,4,UInt8(f==0 ? 4:5),5,0,0,0,0x2C]);word(0);word(0);word(w);word(h);byte(0);byte(8)
  let bytes=lzw(indices);for a in stride(from:0,to:bytes.count,by:255){let b=min(a+255,bytes.count);byte(b-a);gif.append(contentsOf:bytes[a..<b])};byte(0)
  if f%40==0 {print("\(name): \(f)/\(count)");fflush(stdout)}
 }
 byte(0x3B);let url=out.appendingPathComponent(name);try gif.write(to:url)
 let source=CGImageSourceCreateWithURL(url as CFURL,nil)!;precondition(CGImageSourceGetCount(source)==count);precondition(CGImageSourceCreateImageAtIndex(source,count-1,nil) != nil)
 var duration=0.0
 for j in 0..<count {let p=CGImageSourceCopyPropertiesAtIndex(source,j,nil)! as NSDictionary,g=p[kCGImagePropertyGIFDictionary] as! NSDictionary;duration+=(g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as! Double)}
 precondition(abs(duration-40)<0.001)
 return gif.count
}

let bytes=try encode("rank-5-desk-penguin-detail-v8.gif",frame)
print("Detail GIF: \(bytes) bytes")
