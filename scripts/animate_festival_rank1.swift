import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/festival-karakuri/stages-v1")
let w=512,h=768,fps=25,n=300
let tau=Double.pi*2
let space=CGColorSpaceCreateDeviceRGB()
let info=CGImageAlphaInfo.premultipliedLast.rawValue
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-1-world-v2-small-clean.png") as CFURL,nil)!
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
let events:[(Double,Int)] = [(0.8,0),(1.32,1),(1.74,0),(4.2,1),(4.76,0),(7.4,0),(7.9,1),(8.34,0),(10.2,1)]
func ease(_ x:Double)->Double { let u=clamp(x); return u*u*(3-2*u) }
func stroke(_ t:Double,_ hand:Int)->Double {
 var value=0.25
 for (event,j) in events where j==hand {
  let d=t-event
  if d >= -0.48 && d < -0.12 { value=0.25+0.5*ease((d+0.48)/0.36) }
  else if d >= -0.12 && d < 0 { value=0.75*(1-ease((d+0.12)/0.12)) }
  else if d >= 0 && d < 0.13 { value=0.40*ease(d/0.13) }
  else if d >= 0.13 && d < 0.44 { value=0.40-0.15*ease((d-0.13)/0.31) }
 }
 return value
}
func sample(_ p:[UInt8],_ x:Double,_ y:Double,_ c:Int)->Double {
 let xx=max(0,min(Double(w-2),x)),yy=max(0,min(Double(h-2),y)),ix=Int(xx),iy=Int(yy)
 let fx=xx-Double(ix),fy=yy-Double(iy),i=(iy*w+ix)*4+c
 return Double(p[i])*(1-fx)*(1-fy)+Double(p[i+4])*fx*(1-fy)+Double(p[i+w*4])*(1-fx)*fy+Double(p[i+w*4+4])*fx*fy
}
func bachi(_ p:inout [UInt8],_ hand:Int,_ amount:Double) {
 let scale=Double(w)/1024
 let butt=hand==0 ? (295.0,944.0):(405.0,960.0)
 let contact=hand==0 ? (394.0,715.0):(468.0,736.0)
 let angle=amount*(hand==0 ? -0.80:0.70)
 let vx=contact.0-butt.0,vy=contact.1-butt.1
 let tip=(butt.0+vx*cos(angle)-vy*sin(angle),butt.1+vx*sin(angle)+vy*cos(angle))
 let ax=butt.0*scale,ay=butt.1*scale,bx=tip.0*scale,by=tip.1*scale
 let dx=bx-ax,dy=by-ay,len=hypot(dx,dy),ux=dx/len,uy=dy/len
 let xmin=max(0,Int(min(ax,bx)-8)),xmax=min(w-1,Int(max(ax,bx)+8))
 let ymin=max(0,Int(min(ay,by)-8)),ymax=min(h-1,Int(max(ay,by)+8))
 for y in ymin...ymax { for x in xmin...xmax {
  let along=(Double(x)-ax)*ux+(Double(y)-ay)*uy
  let u=clamp(along/len),cx=ax+dx*u,cy=ay+dy*u
  let across=(Double(x)-cx)*(-uy)+(Double(y)-cy)*ux
  let radius=(5.5+1.1*u)*scale
  let dist=hypot(Double(x)-cx,Double(y)-cy),alpha=clamp((radius+0.55-dist)/0.9)
  if alpha>0 {
   let cylinder=sqrt(max(0,1-pow(across/radius,2)))
   let grain=sin(along*0.47+sin(across*2.7))*3+sin(along*0.14+across*4)*2
   let highlight=exp(-pow((across/radius+0.36)/0.30,2))*18
   let shade=0.58+0.42*cylinder
   let end=min(1,max(0.72,(len-along+3)/8))
   blend(&p,x,y,[(153+grain+highlight)*shade*end,(94+grain+highlight*0.8)*shade*end,(46+grain+highlight*0.5)*shade*end],alpha)
  }
 }}
}
func frame(_ f:Int)->[UInt8] {
 let t=Double(f)/Double(fps),s=Double(w)/1024
 var p=base
 // Only the drum skin flexes. Rim, timber, ground and knees cannot warp.
 for y in Int(590*s)..<Int(845*s) { for x in Int(350*s)..<Int(533*s) {
  let px=Double(x)/s,py=Double(y)/s
  let radial=pow((px-439)/89,2)+pow((py-718)/130,2)
  if radial<1 {
   let edge=pow(1-radial,2)
   var displacement=0.0,glow=0.0
   for (event,hand) in events {
    let dt=t-event
    if dt>=0 && dt<0.35 {
     let cx=hand==0 ? 394.0:468.0,cy=hand==0 ? 715.0:736.0
     let d=hypot((px-cx)/1.0,(py-cy)/1.2)
     displacement += sin(d*0.13-dt*65)*exp(-dt*12)*0.85*edge
     glow += exp(-pow(d/42,2))*exp(-dt*15)*2.0
    }
   }
   let i=(y*w+x)*4
   for c in 0..<3 {p[i+c]=UInt8(min(255,max(0,sample(base,Double(x)+displacement*s,Double(y),c)+glow)))}
  }
 }}
 // Two rigid wooden drumsticks, with separate preparation, impact and rebound.
 bachi(&p,0,stroke(t,0));bachi(&p,1,stroke(t,1))
 // Sparse low dust flecks rise from the stand and settle before fading.
 for (event,_) in events {
  let dt=t-event
  if dt>=0 && dt<0.65 {
   for k in 0..<7 {
    let seed=Double(k),life=dt/0.65
    let xx=(350+seed*43+sin(seed*12.7)*15+sin(seed*7)*dt*30)*s
    let yy=(924-(34+seed*3)*sin(Double.pi*life))*s
    let a=sin(Double.pi*life)*0.30
    for y in max(0,Int(yy)-1)...min(h-1,Int(yy)+1) {for x in max(0,Int(xx)-1)...min(w-1,Int(xx)+1) {
     blend(&p,x,y,[149,120,86],max(0,1-hypot(Double(x)-xx,Double(y)-yy))*a)
    }}
   }
  }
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
let out=folder.appendingPathComponent("rank-1-animation-v1-small.gif")
try gif.write(to:out)
let check=CGImageSourceCreateWithURL(out as CFURL,nil)!
precondition(CGImageSourceGetCount(check)==n)

var duration=0.0
for f in 0..<n {
 let props=CGImageSourceCopyPropertiesAtIndex(check,f,nil)! as NSDictionary
 let g=props[kCGImagePropertyGIFDictionary] as! NSDictionary
 duration += (g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as! Double)
}
precondition(abs(duration-12)<0.001)
precondition(CGImageSourceCreateImageAtIndex(check,n-1,nil) != nil)
for f in [0,15,20,24,30,33,40,44,55] {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-1-motion-check-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(frame(f)),nil);precondition(CGImageDestinationFinalize(dest))
}
let first=frame(0),last=frame(n-1)
precondition(first==last,"Loop must join without a jump")
print("Verified \(w)x\(h), \(n) frames, \(duration)s, infinite loop, identical seam, \(gif.count) bytes")
print(out.path)
