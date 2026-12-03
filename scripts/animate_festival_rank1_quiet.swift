import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/festival-karakuri/stages-v1")
let w=512,h=768,fps=25,n=400
let tau=Double.pi*2
let space=CGColorSpaceCreateDeviceRGB()
let info=CGImageAlphaInfo.premultipliedLast.rawValue
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-1-world-v3-quiet.png") as CFURL,nil)!
let original=CGImageSourceCreateImageAtIndex(src,0,nil)!
var base=[UInt8](repeating:0,count:w*h*4)
base.withUnsafeMutableBytes{b in
 let c=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:info)!
 c.interpolationQuality = .high
 c.draw(original,in:CGRect(x:0,y:0,width:w,height:h))
}
func clamp(_ x:Double)->Double { min(1,max(0,x)) }
func blend(_ p:inout [UInt8],_ x:Int,_ y:Int,_ color:[Double],_ a:Double){
 if x<0 || y<0 || x>=w || y>=h {return}
 let i=(y*w+x)*4,alpha=clamp(a)
 for c in 0..<3{p[i+c]=UInt8(min(255,max(0,Double(p[i+c])*(1-alpha)+color[c]*alpha)))}
}
func image(_ p:[UInt8])->CGImage{
 CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:info),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
}
// A small fixed palette eliminates frame-to-frame dithering on the stone.
struct ColorBin { let r:Int; let g:Int; let b:Int; let count:Int }
var histogram: [Int:Int] = [:]
for y in stride(from:0,to:h,by:2) { for x in stride(from:0,to:w,by:2) {
    let i=(y*w+x)*4
    let key=(Int(base[i])>>3)<<10 | (Int(base[i+1])>>3)<<5 | (Int(base[i+2])>>3)
    histogram[key,default:0] += 1
}}
var boxes=[histogram.map { key,count in ColorBin(r:((key>>10)&31)*8+4,g:((key>>5)&31)*8+4,b:(key&31)*8+4,count:count) }]
func spread(_ box:[ColorBin]) -> (Int,Int) {
    let ranges=[box.map(\.r).max()!-box.map(\.r).min()!,box.map(\.g).max()!-box.map(\.g).min()!,box.map(\.b).max()!-box.map(\.b).min()!]
    let axis=ranges.enumerated().max(by:{$0.element<$1.element})!.offset
    return (axis,ranges[axis])
}
while boxes.count<255 {
    let candidate=boxes.indices.filter{boxes[$0].count>1}.max {
        Double(spread(boxes[$0]).1)*sqrt(Double(boxes[$0].reduce(0){$0+$1.count})) < Double(spread(boxes[$1]).1)*sqrt(Double(boxes[$1].reduce(0){$0+$1.count}))
    }
    guard let index=candidate else { break }
    let axis=spread(boxes[index]).0
    let ordered=boxes.remove(at:index).sorted{a,b in (axis==0 ? a.r : axis==1 ? a.g:a.b) < (axis==0 ? b.r : axis==1 ? b.g:b.b)}
    let total=ordered.reduce(0){$0+$1.count}
    var count=0,split=1
    for j in 0..<(ordered.count-1) {count += ordered[j].count;split=j+1;if count>=total/2{break}}
    boxes.append(Array(ordered[..<split]));boxes.append(Array(ordered[split...]))
}
var palette:[[Int]]=[[0,0,0]]+boxes.map {box in
    let total=box.reduce(0){$0+$1.count}
    return [box.reduce(0){$0+$1.r*$1.count}/total,box.reduce(0){$0+$1.g*$1.count}/total,box.reduce(0){$0+$1.b*$1.count}/total]
}
while palette.count<256 {palette.append(palette.last!)}
var colorCache=[Int](repeating:-1,count:32768)
func idx(_ r:UInt8,_ g:UInt8,_ b:UInt8)->UInt8 {
    let key=(Int(r)>>3)<<10 | (Int(g)>>3)<<5 | (Int(b)>>3)
    if colorCache[key]>=0{return UInt8(colorCache[key])}
    let rr=((key>>10)&31)*8+4,gg=((key>>5)&31)*8+4,bb=(key&31)*8+4
    var best=1,distance=Int.max
    for j in 1..<256 {
        let dr=palette[j][0]-rr,dg=palette[j][1]-gg,db=palette[j][2]-bb
        let d=dr*dr*2+dg*dg*3+db*db*2
        if d<distance{distance=d;best=j}
    }
    colorCache[key]=best;return UInt8(best)
}
func loadPixels(_ name:String)->[UInt8] {
 let source=CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL,nil)!
 let im=CGImageSourceCreateImageAtIndex(source,0,nil)!
 var p=[UInt8](repeating:0,count:w*h*4)
 p.withUnsafeMutableBytes { b in
  let c=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:info)!
  c.interpolationQuality = .high;c.draw(im,in:CGRect(x:0,y:0,width:w,height:h))
 }
 return p
}
let plate=loadPixels("rank-1-world-v3-quiet-cleanplate.png")
let scale=Double(w)/1024
func sample(_ p:[UInt8],_ x:Double,_ y:Double,_ c:Int)->Double {
 let xx=max(0,min(Double(w-2),x)),yy=max(0,min(Double(h-2),y)),ix=Int(xx),iy=Int(yy)
 let fx=xx-Double(ix),fy=yy-Double(iy),i=(iy*w+ix)*4+c
 return Double(p[i])*(1-fx)*(1-fy)+Double(p[i+4])*fx*(1-fy)+Double(p[i+w*4])*(1-fx)*fy+Double(p[i+w*4+4])*fx*fy
}
struct Sprite {
 let kind:Int,x:Double,y:Double,width:Double,height:Double,phase:Double
}
let sprites=[
 Sprite(kind:0,x:406,y:506,width:350,height:350,phase:0),
 Sprite(kind:1,x:180,y:739,width:149,height:119,phase:0.2),
 Sprite(kind:1,x:754,y:741,width:174,height:148,phase:2.1),
 Sprite(kind:2,x:70,y:790,width:76,height:99,phase:1.1),
 Sprite(kind:2,x:833,y:856,width:75,height:99,phase:3.3),
 Sprite(kind:3,x:115,y:964,width:105,height:64,phase:0.7),
 Sprite(kind:3,x:650,y:954,width:111,height:66,phase:2.7)
]
func rectangle(_ x:Double,_ y:Double,_ s:Sprite)->Double {
 clamp(min(x-s.x,s.x+s.width-x,y-s.y,s.y+s.height-y)/2.0)
}
func alpha(_ x:Double,_ y:Double,_ s:Sprite)->Double {
 let rect=rectangle(x,y,s)
 if rect<=0{return 0}
 let r=sample(base,x*scale,y*scale,0),g=sample(base,x*scale,y*scale,1),b=sample(base,x*scale,y*scale,2)
 switch s.kind {
 case 0:
  let cloth=clamp((b-r+0.5)/6)*clamp((b-g+0.5)/4)
  return rect*cloth*clamp((y-583)/37)
 case 1:
  let diff=abs(r-sample(plate,x*scale,y*scale,0))+abs(g-sample(plate,x*scale,y*scale,1))+abs(b-sample(plate,x*scale,y*scale,2))
  let plant=clamp((g-r*0.92+1)/5)*clamp((g-b*0.90+1)/7)
  return rect*plant*clamp((diff-14)/25)*clamp((r+g+b-12)/25)
 case 2:
  let diff=abs(r-sample(plate,x*scale,y*scale,0))+abs(g-sample(plate,x*scale,y*scale,1))+abs(b-sample(plate,x*scale,y*scale,2))
  return rect*clamp((g-r*0.92)/6)*clamp((g-b*1.05)/10)*clamp((diff-14)/22)
 default:
  return rect*clamp((r-g*1.3)/12)*clamp((g-b*1.1)/8)
 }
}
var clean=base
for s in sprites {
 let xmin=max(0,Int(s.x*scale)),xmax=min(w-1,Int((s.x+s.width)*scale))
 let ymin=max(0,Int(s.y*scale)),ymax=min(h-1,Int((s.y+s.height)*scale))
 for y in ymin...ymax {for x in xmin...xmax {
  let a=alpha(Double(x)/scale,Double(y)/scale,s),i=(y*w+x)*4
  for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
 }}
}
func offset(_ x:Double,_ y:Double,_ s:Sprite,_ phase:Double)->(Double,Double) {
 switch s.kind {
 case 0:
  let u=clamp((y-595)/252),pinned=pow(u,1.8)
  let billow=(12*sin(phase*2)+4*sin(phase*3+0.6))*pinned
  let ripple=3.2*sin(phase*4-u*5+(x-650)*0.025)*u*u
  return (billow+ripple,(-4*sin(phase*2+0.7)+2*sin(phase*4-u*4))*pinned)
 case 1,2:
  let u=clamp((s.y+s.height-y)/s.height),strength=s.kind==2 ? 15.0:9.0
  let wave=sin(phase*2+s.phase+(x-s.x)*0.018)+0.28*sin(phase*3+s.phase*2-u*2)
  return (strength*pow(u,1.6)*wave,1.6*u*sin(phase*2+s.phase+u*2))
 default:
  let cx=s.x+s.width*0.58,cy=s.y+s.height*0.55
  let a=0.038*sin(phase*2+s.phase)+0.012*sin(phase*3+s.phase)
  let dx=x-cx,dy=y-cy
  return (dx*cos(a)-dy*sin(a)-dx,dx*sin(a)+dy*cos(a)-dy-1.2*sin(phase*2+s.phase)*clamp(abs(dx)/45))
 }
}
func frame(_ f:Int)->[UInt8] {
 let f=f==n-1 ? 0:f
 let phase=tau*Double(f)/Double(n)
 var p=clean
 for s in sprites {
  let margin=23.0
  let xmin=max(0,Int((s.x-margin)*scale)),xmax=min(w-1,Int((s.x+s.width+margin)*scale))
  let ymin=max(0,Int((s.y-margin)*scale)),ymax=min(h-1,Int((s.y+s.height+margin)*scale))
  for y in ymin...ymax {for x in xmin...xmax {
   let px=Double(x)/scale,py=Double(y)/scale
   var sx=px,sy=py
   for _ in 0..<4 {let d=offset(sx,sy,s,phase);sx=px-d.0;sy=py-d.1}
   let a=alpha(sx,sy,s)
   if a>0 {
    let i=(y*w+x)*4
    for c in 0..<3 {p[i+c]=UInt8(min(255,max(0,Double(p[i+c])*(1-a)+sample(base,sx*scale,sy*scale,c)*a)))}
   }
  }}
 }
 return p
}
func lzw(_ bytes:[UInt8])->[UInt8]{
 var out:[UInt8]=[],acc=0,bits=0
 func emit(_ c:Int){acc |= c<<bits;bits += 9;while bits>=8{out.append(UInt8(acc&255));acc >>= 8;bits -= 8}}
 var table:[Int:Int]=[:],next=258,prefix=Int(bytes[0]);emit(256)
 for v in bytes.dropFirst(){let b=Int(v),key=(prefix<<8)|b
  if let code=table[key]{prefix=code}else{emit(prefix);table[key]=next;next += 1;prefix=b;if next>=500{emit(256);table.removeAll(keepingCapacity:true);next=258}}
 }
 emit(prefix);emit(257);if bits>0{out.append(UInt8(acc&255))};return out
}
var gif=Data("GIF89a".utf8)
func byte(_ x:Int){gif.append(UInt8(x))}
func word(_ x:Int){byte(x&255);byte((x>>8)&255)}
word(w);word(h);byte(0xF7);byte(0);byte(0)
for color in palette {for c in color {byte(c)}}
gif.append(contentsOf:[0x21,0xFF,11]);gif.append(Data("NETSCAPE2.0".utf8));gif.append(contentsOf:[3,1,0,0,0])
var previous=[UInt8](repeating:0,count:w*h)
for f in 0..<n{
 let p=frame(f)
 let left=0,top=0,width=w,height=h
 var indices:[UInt8]=[]
 for y in top..<(top+height){for x in left..<(left+width){let k=y*w+x,i=k*4,v=idx(p[i],p[i+1],p[i+2]);indices.append(f>0 && previous[k]==v ? 0:v);previous[k]=v}}
 // Transparency uses index 0 only on delta frames; black is opaque on first.
 gif.append(contentsOf:[0x21,0xF9,4,UInt8(f==0 ? 4:5),4,0,0,0,0x2C]);word(left);word(top);word(width);word(height);byte(0);byte(8)
 let data=lzw(indices)
 for start in stride(from:0,to:data.count,by:255){let end=min(start+255,data.count);byte(end-start);gif.append(contentsOf:data[start..<end])};byte(0)
 if f%50==0{print("Rendered \(f)/\(n)")}
}
byte(0x3B)
let out=folder.appendingPathComponent("rank-1-animation-v2-quiet.gif")
try gif.write(to:out)
let check=CGImageSourceCreateWithURL(out as CFURL,nil)!
precondition(CGImageSourceGetCount(check)==n)

var duration=0.0
for f in 0..<n {
 let props=CGImageSourceCopyPropertiesAtIndex(check,f,nil)! as NSDictionary
 let g=props[kCGImagePropertyGIFDictionary] as! NSDictionary
 duration += (g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as! Double)
}
precondition(abs(duration-16)<0.001)
precondition(CGImageSourceCreateImageAtIndex(check,n-1,nil) != nil)
for f in [0,35,75,130,180] {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-1-quiet-motion-check-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(frame(f)),nil);precondition(CGImageDestinationFinalize(dest))
}
let first=frame(0),last=frame(n-1)
precondition(first==last,"Loop must join without a jump")
print("Verified \(w)x\(h), \(n) frames, \(duration)s, infinite loop, identical seam, \(gif.count) bytes")
print(out.path)
