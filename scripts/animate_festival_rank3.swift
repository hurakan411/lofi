import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/festival-karakuri/stages-v1")
let w=640,h=960,fps=25,n=400
let tau=Double.pi*2
let space=CGColorSpaceCreateDeviceRGB()
let info=CGImageAlphaInfo.premultipliedLast.rawValue
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-3-world-v2-cloth.png") as CFURL,nil)!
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
let plate=loadPixels("rank-3-world-v2-cleanplate.png")
let scale=Double(w)/1024
typealias Pt=(Double,Double)
func polygon(_ x:Double,_ y:Double,_ points:[Pt])->Double {
 var inside=false,d=999.0
 for k in points.indices {
  let a=points[k],b=points[(k+1)%points.count]
  if (a.1>y) != (b.1>y),x<(b.0-a.0)*(y-a.1)/(b.1-a.1)+a.0 {inside.toggle()}
  let dx=b.0-a.0,dy=b.1-a.1,t=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
  d=min(d,hypot(x-a.0-t*dx,y-a.1-t*dy))
 }
 return inside ? clamp(d/0.7):0
}
func color(_ x:Double,_ y:Double)->[Double] {(0..<3).map{sample(base,x*scale,y*scale,$0)}}
func diff(_ x:Double,_ y:Double)->Double {(0..<3).reduce(0){$0+abs(sample(base,x*scale,y*scale,$1)-sample(plate,x*scale,y*scale,$1))}}
func capsule(_ x:Double,_ y:Double,_ a:Pt,_ b:Pt,_ r:Double)->Double {
 let dx=b.0-a.0,dy=b.1-a.1,t=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
 return clamp((r-hypot(x-a.0-t*dx,y-a.1-t*dy))/0.6)
}
let armL:[Pt]=[(261,780),(266,779),(271,783),(272,791),(278,794),(284,794),(288,791),(292,793),(295,798),(291,802),(283,804),(275,805),(267,801),(263,794)]
let armR:[Pt]=[(290,783),(296,783),(302,788),(309,789),(315,787),(319,787),(323,791),(321,796),(316,799),(308,798),(298,796),(292,792)]
func stick(_ x:Double,_ y:Double,_ hand:Int,_ padding:Double=0)->Double {
 let a:Pt=hand==0 ? (288,797):(316,793),b:Pt=hand==0 ? (312,772):(329,773)
 return max(capsule(x,y,a,b,2.2+padding),clamp((3.1+padding-hypot(x-b.0,y-b.1))/0.6))
}
let curtainL:[Pt]=[(166,603),(208,605),(244,604),(287,600),(328,597),(376,595),(371,614),(358,637),(339,656),(315,672),(284,683),(249,690),(207,691),(170,686)]
let curtainR:[Pt]=[(379,596),(413,597),(453,599),(505,604),(507,667),(494,673),(469,676),(441,673),(416,665),(397,650),(384,631)]
let lantern:[Pt]=[(231,633),(238,633),(241,642),(251,647),(263,653),(262,659),(258,663),(259,681),(254,690),(243,695),(231,695),(220,688),(215,681),(216,660),(212,655),(219,649),(229,643)]
let roof:[Pt]=[(74,616),(143,581),(224,544),(380,450),(439,505),(576,582),(575,599),(539,614),(522,624),(429,584),(384,536),(339,567),(248,620),(158,649),(97,641)]
func fixedArchitecture(_ x:Double,_ y:Double)->Bool {
 if polygon(x,y,roof)>0{return true}
 return (x>140 && x<176 && y>640 && y<816)||(x>211 && x<240 && y>604 && y<852)||(x>506 && x<536 && y>589 && y<824)||(x>399 && x<424 && y>650 && y<826)||(x>109 && x<204 && y>804 && y<902)
}
struct Sprite {let kind:Int,x:Double,y:Double,width:Double,height:Double,phase:Double}
let sprites=[
 Sprite(kind:0,x:162,y:592,width:216,height:104,phase:0),
 Sprite(kind:1,x:376,y:593,width:135,height:89,phase:1.5),
 Sprite(kind:2,x:369,y:596,width:18,height:62,phase:0),
 Sprite(kind:3,x:209,y:631,width:57,height:67,phase:0),
 Sprite(kind:4,x:336,y:658,width:104,height:119,phase:0),
 Sprite(kind:5,x:255,y:763,width:62,height:45,phase:0),
 Sprite(kind:6,x:288,y:763,width:47,height:39,phase:0),
 Sprite(kind:7,x:454,y:721,width:51,height:72,phase:0),
 Sprite(kind:8,x:501,y:767,width:41,height:36,phase:0),
 Sprite(kind:9,x:220,y:337,width:315,height:178,phase:0.3),
 Sprite(kind:9,x:64,y:429,width:237,height:215,phase:2.0),
 Sprite(kind:9,x:486,y:465,width:267,height:289,phase:4.2),
 Sprite(kind:9,x:24,y:641,width:142,height:252,phase:1.1),
 Sprite(kind:9,x:745,y:783,width:226,height:224,phase:3.0),
 Sprite(kind:10,x:235,y:939,width:155,height:120,phase:0.8),
 Sprite(kind:10,x:569,y:877,width:159,height:111,phase:2.3)
]
func rect(_ x:Double,_ y:Double,_ s:Sprite)->Double {clamp(min(x-s.x,s.x+s.width-x,y-s.y,s.y+s.height-y)/1.4)}
func alpha(_ x:Double,_ y:Double,_ s:Sprite)->Double {
 let rct=rect(x,y,s);if rct<=0{return 0}
 switch s.kind {
 case 0:return polygon(x,y,curtainL)*clamp((y-599)/13)
 case 1:return polygon(x,y,curtainR)*clamp((y-602)/13)
 case 2:return max(capsule(x,y,(377,598),(377,638),1.9),polygon(x,y,[(374,634),(380,634),(382,644),(386,656),(369,656),(372,646)]))
 case 3:return polygon(x,y,lantern)
 case 4:
  let c=color(x,y)
  return rct*clamp((c[2]-c[0]+4)/6)*clamp((c[2]-c[1]+3)/5)*clamp((y-678)/25)
 case 5:return max(polygon(x,y,armL),stick(x,y,0))
 case 6:return max(polygon(x,y,armR),stick(x,y,1))*(1-max(polygon(x,y,armL),stick(x,y,0)))
 case 7:
  return max(clamp((1.01-hypot((x-480)/21.5,(y-762)/24.5))/0.025),capsule(x,y,(481,725),(480,738),1.8))
 case 8:return max(capsule(x,y,(508,797),(535,773),2.1),clamp((5.2-hypot(x-535,y-773))/0.7))
 default:
  if fixedArchitecture(x,y){return 0}
  let c=color(x,y),r=c[0],g=c[1],b=c[2]
  let backing=(0..<3).map{sample(plate,x*scale,y*scale,$0)}.max()!
  // Against the black void, preserve the complete silhouette including dark blue leaves and thin twigs.
  if backing<5 {return rct*clamp((max(r,g,b)-0.8)/3.5)}
  let green=clamp((g-r*0.88+3)/5)*clamp((g-b*0.74+4)/5)
  let warm=clamp((r-g*1.18)/12)*clamp((g-b*1.1)/8)
  return rct*max(green,warm)*clamp((diff(x,y)-8)/8)*clamp((r+g+b-12)/20)
 }
}
var clean=base
for s in sprites {
 for y in max(0,Int(s.y*scale))...min(h-1,Int((s.y+s.height)*scale)) {for x in max(0,Int(s.x*scale))...min(w-1,Int((s.x+s.width)*scale)) {
  let a=alpha(Double(x)/scale,Double(y)/scale,s),i=(y*w+x)*4
  for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
 }}
}
// Erase full antialiased backing of both original sticks, never only their centerlines.
for y in Int(764*scale)...Int(805*scale) {for x in Int(280*scale)...Int(338*scale) {
 let a=max(stick(Double(x)/scale,Double(y)/scale,0,5),stick(Double(x)/scale,Double(y)/scale,1,5)),i=(y*w+x)*4
 for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
}}
let hits:[(Double,Int)]=[(1,0),(1.62,1),(2.18,0),(4.9,1),(5.55,0),(8,0),(8.6,1),(9.16,0),(12,1),(12.6,0),(13.22,1)]
let gongHits=[4.2,10.7,14.4]
func ease(_ t:Double)->Double {let u=clamp(t);return u*u*(3-2*u)}
func envelope(_ t:Double,_ event:Double)->Double {
 let d=t-event
 if d>=(-0.48) && d<(-0.14) {return -0.12*ease((d+0.48)/0.34)}
 if d>=(-0.14) && d<0 {return -0.12+1.12*ease((d+0.14)/0.14)}
 if d>=0 && d<0.12 {return 1-0.63*ease(d/0.12)}
 if d>=0.12 && d<0.52 {return 0.37*(1-ease((d-0.12)/0.4))}
 return 0
}
func armAngle(_ t:Double,_ hand:Int)->Double {hits.filter{$0.1==hand}.reduce(0){$0+envelope(t,$1.0)}*(hand==0 ? 0.67:0.89)}
func rotated(_ x:Double,_ y:Double,_ pivot:Pt,_ a:Double)->Pt {
 let dx=x-pivot.0,dy=y-pivot.1
 return (pivot.0+dx*cos(a)-dy*sin(a),pivot.1+dx*sin(a)+dy*cos(a))
}
func inverse(_ x:Double,_ y:Double,_ s:Sprite,_ phase:Double,_ t:Double)->Pt {
 if s.kind==2 {return rotated(x,y,(377,598),-0.10*sin(phase*2+0.3))}
 if s.kind==3 {return rotated(x,y,(234,637),-0.085*sin(phase*2))}
 if s.kind==5 {return rotated(x,y,(265,784),-armAngle(t,0))}
 if s.kind==6 {return rotated(x,y,(296,787),-armAngle(t,1))}
 if s.kind==7 {
  var a=0.035*sin(phase*2+1.3)
  for hit in gongHits {let d=t-hit;if d>=0 && d<1 {a += 0.08*exp(-d*4)*sin(d*24)}}
  return rotated(x,y,(481,725),-a)
 }
 if s.kind==8 {let a=gongHits.reduce(0){$0+envelope(t,$1)}*(-0.98);return rotated(x,y,(508,797),-a)}
 var sx=x,sy=y
 for _ in 0..<4 {
  var dx=0.0,dy=0.0
  if s.kind==0 || s.kind==1 {
   let u=clamp((sy-606)/(s.kind==0 ? 84:70)),p=pow(u,1.6)
   dx=(9*sin(phase*2+s.phase)+3.5*sin(phase*3-u*3+s.phase))*p
   dy=3.7*sin(phase*2+s.phase+(sx-s.x)*0.022-u*3)*p
  } else if s.kind==4 {
   let u=clamp((sy-681)/95)
   dx=(15*sin(phase*2)+4*sin(phase*3-u*4))*pow(u,1.7)
   dy=3.2*sin(phase*3-u*3)*u*u
  } else {
   let u=clamp((s.y+s.height-sy)/s.height),amp=s.kind==10 ? 20.0:23.0
   dx=amp*pow(u,1.5)*(sin(phase*2+s.phase+(sx-s.x)*0.013)+0.24*sin(phase*3+s.phase*2-u*2))
   dy=3*u*sin(phase*2+s.phase+u*2)
  }
  sx=x-dx;sy=y-dy
 }
 return (sx,sy)
}
func frame(_ input:Int)->[UInt8] {
 let f=input==n-1 ? 0:input,t=Double(f)/Double(fps),phase=tau*Double(f)/Double(n)
 var p=clean
 let ordered=sprites.filter{$0.kind>=9}+sprites.filter{$0.kind<9 && $0.kind != 5 && $0.kind != 6}+[sprites[6],sprites[5]]
 for s in ordered {
  let margin=(s.kind==5 || s.kind==6) ? 45.0:36.0
  let xmin=max(0,Int((s.x-margin)*scale)),xmax=min(w-1,Int((s.x+s.width+margin)*scale))
  let ymin=max(0,Int((s.y-margin)*scale)),ymax=min(h-1,Int((s.y+s.height+margin)*scale))
  for y in ymin...ymax {for x in xmin...xmax {
   let px=Double(x)/scale,py=Double(y)/scale
   if s.kind>=9 && fixedArchitecture(px,py){continue}
   let (sx,sy)=inverse(px,py,s,phase,t),a=alpha(sx,sy,s)
   if a>0 {
    let i=(y*w+x)*4
    let light=s.kind==3 ? 0.985+0.015*sin(phase*3+0.3):1.0
    for c in 0..<3 {p[i+c]=UInt8(min(255,max(0,Double(p[i+c])*(1-a)+sample(base,sx*scale,sy*scale,c)*a*light)))}
   }
  }}
 }
 // Static shoulder joints keep each rigid arm physically connected to the torso.
 for (cx,cy,r) in [(265.0,784.0,3.0),(296.0,787.0,2.7)] {
  for y in Int((cy-r-1)*scale)...Int((cy+r+1)*scale) {for x in Int((cx-r-1)*scale)...Int((cx+r+1)*scale) {
   let a=clamp((r-hypot(Double(x)/scale-cx,Double(y)/scale-cy))/0.7),i=(y*w+x)*4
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
let out=folder.appendingPathComponent("rank-3-animation-v1.gif")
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
for f in [0,25,41,75,105,180,250,360] {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-3-motion-check-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(frame(f)),nil);precondition(CGImageDestinationFinalize(dest))
}
for f in [0,25,41,100,180,300] {
 let p=frame(f)
 for y in Int(831*scale)...Int(841*scale) {for x in Int(266*scale)...Int(296*scale) {
  let i=(y*w+x)*4
  precondition(p[i]==base[i] && p[i+1]==base[i+1] && p[i+2]==base[i+2], "Feet must remain fixed")
 }}
}
print("Verified: feet stay fixed through every checked pose")
let first=frame(0),last=frame(n-1)
precondition(first==last,"Loop seam must match")
print("Verified \(w)x\(h), \(n) frames, \(duration) seconds, identical seam, \(gif.count) bytes")
print(out.path)
