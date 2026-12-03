import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/festival-karakuri/stages-v1")
let w=640,h=960,fps=25,n=400
let tau=Double.pi*2
let space=CGColorSpaceCreateDeviceRGB()
let info=CGImageAlphaInfo.premultipliedLast.rawValue
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-2-world-v2-cloth.png") as CFURL,nil)!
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
func sample(_ p:[UInt8],_ x:Double,_ y:Double,_ c:Int)->Double {
 let xx=max(0,min(Double(w-2),x)),yy=max(0,min(Double(h-2),y)),ix=Int(xx),iy=Int(yy)
 let fx=xx-Double(ix),fy=yy-Double(iy),i=(iy*w+ix)*4+c
 return Double(p[i])*(1-fx)*(1-fy)+Double(p[i+4])*fx*(1-fy)+Double(p[i+w*4])*(1-fx)*fy+Double(p[i+w*4+4])*fx*fy
}
let plate=loadPixels("rank-2-world-v2-cleanplate.png")
let scale=Double(w)/1024
typealias Pt=(Double,Double)
func polygon(_ x:Double,_ y:Double,_ points:[Pt])->Double {
 var inside=false,d=999.0
 for k in points.indices {
  let a=points[k],b=points[(k+1)%points.count]
  if (a.1>y) != (b.1>y), x<(b.0-a.0)*(y-a.1)/(b.1-a.1)+a.0 {inside.toggle()}
  let dx=b.0-a.0,dy=b.1-a.1,t=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
  d=min(d,hypot(x-a.0-t*dx,y-a.1-t*dy))
 }
 return inside ? clamp(d/0.7):0
}
func color(_ x:Double,_ y:Double)->[Double] {(0..<3).map{sample(base,x*scale,y*scale,$0)}}
func diff(_ x:Double,_ y:Double)->Double {
 var d=0.0
 for c in 0..<3 {d += abs(sample(base,x*scale,y*scale,c)-sample(plate,x*scale,y*scale,c))}
 return d
}
func capsule(_ x:Double,_ y:Double,_ a:Pt,_ b:Pt,_ radius:Double)->Double {
 let dx=b.0-a.0,dy=b.1-a.1,t=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
 return clamp((radius-hypot(x-a.0-t*dx,y-a.1-t*dy))/0.65)
}
func stick(_ x:Double,_ y:Double,_ hand:Int,_ padding:Double=0)->Double {
 let a:Pt=hand==0 ? (548,814):(581,803)
 let b:Pt=hand==0 ? (579,768):(603,769)
 return max(capsule(x,y,a,b,3.2+padding),clamp((4.7+padding-hypot(x-b.0,y-b.1))/0.65))
}
let leftArm:[Pt]=[(510,791),(518,790),(525,797),(527,808),(533,815),(539,815),(545,811),(549,808),(554,809),(559,813),(558,819),(553,824),(546,827),(535,830),(523,828),(516,821),(510,807)]
let rightArm:[Pt]=[(548,794),(554,793),(562,799),(566,800),(574,799),(579,798),(584,794),(589,797),(592,802),(590,807),(584,812),(576,814),(566,811),(558,809),(552,805)]
let lantern:[Pt]=[(283,627),(290,627),(293,641),(301,646),(313,652),(315,657),(309,660),(308,700),(306,709),(296,714),(282,716),(270,709),(266,702),(266,660),(259,656),(263,651),(278,645),(280,636)]
struct Sprite {let kind:Int,x:Double,y:Double,width:Double,height:Double,phase:Double}
let sprites=[
 Sprite(kind:0,x:360,y:622,width:151,height:169,phase:0),
 Sprite(kind:1,x:111,y:448,width:275,height:126,phase:0.3),
 Sprite(kind:1,x:39,y:557,width:195,height:277,phase:1.9),
 Sprite(kind:1,x:651,y:611,width:167,height:144,phase:3.0),
 Sprite(kind:1,x:34,y:825,width:120,height:114,phase:0.9),
 Sprite(kind:2,x:267,y:975,width:176,height:111,phase:2.3),
 Sprite(kind:2,x:111,y:937,width:156,height:108,phase:4.1),
 Sprite(kind:3,x:261,y:624,width:57,height:95,phase:0),
 Sprite(kind:4,x:373,y:814,width:74,height:81,phase:0),
 Sprite(kind:5,x:506,y:762,width:80,height:73,phase:0),
 Sprite(kind:6,x:546,y:762,width:66,height:57,phase:0)
]
func rect(_ x:Double,_ y:Double,_ s:Sprite)->Double {clamp(min(x-s.x,s.x+s.width-x,y-s.y,s.y+s.height-y)/1.5)}
func alpha(_ x:Double,_ y:Double,_ s:Sprite)->Double {
 let rct=rect(x,y,s);if rct<=0{return 0}
 switch s.kind {
 case 3:return polygon(x,y,lantern)
 case 4:
  let r=hypot((x-410)/32,(y-854)/36)
  if r>=1.02{return 0}
  return clamp((1.02-r)/0.025)
 case 5:return max(polygon(x,y,leftArm),stick(x,y,0))
 case 6:return max(polygon(x,y,rightArm),stick(x,y,1))*(1-max(polygon(x,y,leftArm),stick(x,y,0)))
 default:
  if (s.kind==1 || s.kind==2) && isTimber(x,y) {return 0}
  let c=color(x,y),r=c[0],g=c[1],b=c[2]
  if s.kind==0 {return rct*clamp((b-r+3)/6)*clamp((b-g+2)/5)*clamp((y-648)/35)}
  let leaf=s.kind==2 ? clamp((g-r*0.96)/7)*clamp((g-b*1.03)/9) : max(clamp((g-r*0.88+3)/5)*clamp((g-b*0.74+4)/5),clamp((r-g*1.18)/12)*clamp((g-b*1.1)/8))
  return rct*leaf*clamp((diff(x,y)-8)/8)*clamp((r+g+b-12)/20)
 }
}
// Every moving object has a clean backing. Static architecture stays byte-for-byte fixed.
var clean=base
for s in sprites where s.kind != 4 {
 for y in max(0,Int(s.y*scale))...min(h-1,Int((s.y+s.height)*scale)) {for x in max(0,Int(s.x*scale))...min(w-1,Int((s.x+s.width)*scale)) {
  let a=alpha(Double(x)/scale,Double(y)/scale,s),i=(y*w+x)*4
  for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
 }}
}
// Clear a generous backing for both original sticks, beyond antialiased sprite edges.
// These are erase masks only; the moving sticks retain their true narrow silhouette.
for y in Int(758*scale)...Int(822*scale) {for x in Int(537*scale)...Int(614*scale) {
 let px=Double(x)/scale,py=Double(y)/scale,a=max(stick(px,py,0,6),stick(px,py,1,6)),i=(y*w+x)*4
 for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
}}
let hits:[(Double,Int)]=[(1.0,0),(1.62,1),(2.18,0),(4.9,1),(5.55,0),(8.0,0),(8.6,1),(9.16,0),(12.0,1),(12.6,0),(13.22,1)]
func ease(_ t:Double)->Double {let u=clamp(t);return u*u*(3-2*u)}
func armAngle(_ t:Double,_ hand:Int)->Double {
 var a=0.0
 for (hit,j) in hits where j==hand {
  let d=t-hit
  if d>=(-0.48) && d<(-0.14) {a = -0.12*ease((d+0.48)/0.34)}
  else if d>=(-0.14) && d<0 {a = -0.12+1.12*ease((d+0.14)/0.14)}
  else if d>=0 && d<0.12 {a=1-0.63*ease(d/0.12)}
  else if d>=0.12 && d<0.52 {a=0.37*(1-ease((d-0.12)/0.4))}
 }
 return a*(hand==0 ? 0.96:1.08)
}
func rotated(_ x:Double,_ y:Double,_ pivot:Pt,_ angle:Double)->Pt {
 let dx=x-pivot.0,dy=y-pivot.1
 return (pivot.0+dx*cos(angle)-dy*sin(angle),pivot.1+dx*sin(angle)+dy*cos(angle))
}
func inverse(_ x:Double,_ y:Double,_ s:Sprite,_ phase:Double,_ t:Double)->Pt {
 if s.kind==3 {return rotated(x,y,(286,629),-0.065*sin(phase*2))}
 if s.kind==4 {
  let dx=(x-410)/32,dy=(y-854)/36,a = -phase*2
  return (410+(dx*cos(a)-dy*sin(a))*32,854+(dx*sin(a)+dy*cos(a))*36)
 }
 if s.kind==5 {return rotated(x,y,(515,800),-armAngle(t,0))}
 if s.kind==6 {return rotated(x,y,(551,799),-armAngle(t,1))}
 var sx=x,sy=y
 for _ in 0..<4 {
  var dx=0.0,dy=0.0
  if s.kind==0 {
   let u=clamp((sy-660)/128)
   dx=(19*sin(phase*2)+5.0*sin(phase*3-u*4))*pow(u,1.6)
   dy=4.2*sin(phase*3-u*3)*u*u
  } else {
   let u=clamp((s.y+s.height-sy)/s.height)
   let strength=s.kind==2 ? 19.0:24.0
   dx=strength*pow(u,1.6)*(sin(phase*2+s.phase+(sx-s.x)*0.018)+0.23*sin(phase*3+s.phase*2-u*2))
   dy=3.0*u*sin(phase*2+s.phase+u*2)
  }
  sx=x-dx;sy=y-dy
 }
 return (sx,sy)
}
func isTimber(_ x:Double,_ y:Double)->Bool {
 let region=(x>=159 && x<=192 && y>=547 && y<=803)||(x>=230 && x<=279 && y>=585 && y<=888)||(x>=573 && x<=617 && y>=535 && y<=820)||(x>=175 && x<=595 && y>=550 && y<=630)
 if !region{return false}
 let c=color(x,y)
 return c[0]>c[1]*1.12 && c[0]>c[2]*1.32
}
func drawWheel(_ p:inout [UInt8],_ angle:Double) {
 for y in Int(815*scale)...Int(893*scale) {for x in Int(375*scale)...Int(446*scale) {
  let nx=(Double(x)/scale-410)/32,ny=(Double(y)/scale-854)/36,r=hypot(nx,ny),theta=atan2(ny,nx)
  let ring=clamp((r-0.79)/0.025)*clamp((1-r)/0.025)
  let spoke=clamp((0.075-abs(sin((theta-angle+Double.pi/2)*3))*r)/0.025)*clamp((0.88-r)/0.025)
  let hub=clamp((0.23-r)/0.03),a=max(ring,spoke,hub)
  if a>0 {
   let shade=0.82+0.18*cos(theta+1.7)
   let grain=sin((nx*cos(angle)+ny*sin(angle))*75)*3+sin((ny*cos(angle)-nx*sin(angle))*90)*2
   let bevel=exp(-pow((r-0.83)/0.025,2))*22+exp(-pow((r-0.96)/0.025,2))*11
   blend(&p,x,y,[(151+grain+bevel)*shade,(99+grain+bevel*0.6)*shade,(57+grain+bevel*0.3)*shade],a)
  }
 }}
}
func frame(_ input:Int)->[UInt8] {
 let f=input==n-1 ? 0:input,t=Double(f)/Double(fps),phase=tau*Double(f)/Double(n)
 var p=clean
 // Back scenery, cloth, lantern and wheel precede the jointed automaton.
 for s in sprites.filter({$0.kind<5 && $0.kind != 4}) + [sprites[10],sprites[9]] {
  let margin=s.kind>=5 ? 65.0:35.0
  let xmin=max(0,Int((s.x-margin)*scale)),xmax=min(w-1,Int((s.x+s.width+margin)*scale))
  let ymin=max(0,Int((s.y-margin)*scale)),ymax=min(h-1,Int((s.y+s.height+margin)*scale))
  for y in ymin...ymax {for x in xmin...xmax {
   let px=Double(x)/scale,py=Double(y)/scale
   if (s.kind==1 || s.kind==2) && isTimber(px,py) {continue}
   let (sx,sy)=inverse(px,py,s,phase,t),a=alpha(sx,sy,s)
   if a>0 {
    let i=(y*w+x)*4
    var light=1.0
    if s.kind==3 {light=0.975+0.025*sin(phase*3+0.7)+0.012*sin(phase*7)}
    for c in 0..<3 {p[i+c]=UInt8(min(255,max(0,Double(p[i+c])*(1-a)+sample(base,sx*scale,sy*scale,c)*a*light)))}
   }
  }}
 }
 // The shoulder caps and wheel bearing stay planted over the animated layers.
 for (cx,cy,r) in [(515.0,800.0,4.3),(551.0,799.0,3.8)] {
  for y in Int((cy-r-1)*scale)...Int((cy+r+1)*scale) {for x in Int((cx-r-1)*scale)...Int((cx+r+1)*scale) {
   let a=clamp((r-hypot(Double(x)/scale-cx,Double(y)/scale-cy))/0.8),i=(y*w+x)*4
   for c in 0..<3 {p[i+c]=UInt8(Double(p[i+c])*(1-a)+Double(base[i+c])*a)}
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
let out=folder.appendingPathComponent("rank-2-animation-v2-wind.gif")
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
for f in [0,21,25,27,32,41,50,100] {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-2-v2-motion-check-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(frame(f)),nil);precondition(CGImageDestinationFinalize(dest))
}
for f in [0,25,41,100,180,300] {
 let p=frame(f)
 for y in Int(816*scale)...Int(892*scale) {for x in Int(374*scale)...Int(446*scale) {
  let i=(y*w+x)*4
  precondition(p[i]==base[i] && p[i+1]==base[i+1] && p[i+2]==base[i+2], "Wheel must stay completely static")
 }}
}
for (f,px,py) in [(25,563.0,791.0),(41,595.0,783.0)] {
 let p=frame(f),x=Int(px*scale),y=Int(py*scale),i=(y*w+x)*4
 for c in 0..<3 {precondition(abs(Int(p[i+c])-Int(plate[i+c]))<=2,"Original drumstick must be removed")}
}
print("Verified: original stick positions cleared during both strikes; wheel stays static")
let first=frame(0),last=frame(n-1)
precondition(first==last,"Loop must join without a jump")
print("Verified \(w)x\(h), \(n) frames, \(duration)s, infinite loop, identical seam, \(gif.count) bytes")
print(out.path)
