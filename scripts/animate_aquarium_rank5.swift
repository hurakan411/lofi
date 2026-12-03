import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Registered layers, not full-frame image warps. Coordinates use the 899 x 1750 concept.
let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v1")
let w=576,h=1120,fps=20,n=800,sw=899,sh=1750
let sx=Double(w)/Double(sw),sy=Double(h)/Double(sh),tau=Double.pi*2
let cs=CGColorSpaceCreateDeviceRGB(),bi=CGImageAlphaInfo.premultipliedLast.rawValue
typealias Pt=(Double,Double)
func clamp(_ v:Double)->Double {max(0,min(1,v))}
func smooth(_ v:Double)->Double {let q=clamp(v);return q*q*(3-2*q)}
func load(_ name:String,_ ww:Int,_ hh:Int)->[UInt8] {
 let s=CGImageSourceCreateWithURL(folder.appendingPathComponent(name) as CFURL,nil)!
 let im=CGImageSourceCreateImageAtIndex(s,0,nil)!
 var a=[UInt8](repeating:0,count:ww*hh*4)
 a.withUnsafeMutableBytes {p in
  let c=CGContext(data:p.baseAddress,width:ww,height:hh,bitsPerComponent:8,bytesPerRow:ww*4,space:cs,bitmapInfo:bi)!
  c.interpolationQuality = .high;c.draw(im,in:CGRect(x:0,y:0,width:ww,height:hh))
 };return a
}
let original=load("rank-5-world.png",sw,sh),plate=load("rank-5-cleanplate.png",sw,sh)
let base=load("rank-5-cleanplate.png",w,h)
func sample(_ p:[UInt8],_ x:Double,_ y:Double,_ c:Int)->Double {
 let xx=max(0,min(Double(sw-2),x)),yy=max(0,min(Double(sh-2),y)),ix=Int(xx),iy=Int(yy)
 let fx=xx-Double(ix),fy=yy-Double(iy),i=(iy*sw+ix)*4+c
 return Double(p[i])*(1-fx)*(1-fy)+Double(p[i+4])*fx*(1-fy)+Double(p[i+sw*4])*(1-fx)*fy+Double(p[i+sw*4+4])*fx*fy
}
func blend(_ p:inout [UInt8],_ x:Int,_ y:Int,_ rgb:[Double],_ alpha:Double) {
 guard x>=0 && y>=0 && x<w && y<h else{return};let a=clamp(alpha),i=(y*w+x)*4
 for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1-a)+rgb[c]*a)))}
}
func polygon(_ x:Double,_ y:Double,_ pts:[Pt])->Bool {
 var yes=false
 for j in pts.indices {let a=pts[j],b=pts[(j+1)%pts.count]
  if (a.1>y) != (b.1>y),x<(b.0-a.0)*(y-a.1)/(b.1-a.1)+a.0 {yes.toggle()}
 };return yes
}
func image(_ p:[UInt8],_ ww:Int=w,_ hh:Int=h)->CGImage {
 CGImage(width:ww,height:hh,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:ww*4,space:cs,bitmapInfo:CGBitmapInfo(rawValue:bi),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
}
func png(_ p:[UInt8],_ name:String,_ ww:Int=w,_ hh:Int=h) {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(p,ww,hh),nil);precondition(CGImageDestinationFinalize(dest))
}
if CommandLine.arguments.contains("--inspect") {
 let im=image(original,sw,sh)
 for (name,rect) in [("keeper-crop.png",CGRect(x:30,y:1350,width:210,height:330)),("ray-crop.png",CGRect(x:85,y:235,width:400,height:210)),("jelly-crop.png",CGRect(x:620,y:905,width:279,height:140)),("fish-crop.png",CGRect(x:710,y:500,width:124,height:49)),("machines-crop.png",CGRect(x:484,y:680,width:340,height:210))] {
  let crop=im.cropping(to:rect)!,d=CGImageDestinationCreateWithURL(folder.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
  CGImageDestinationAddImage(d,crop,nil);precondition(CGImageDestinationFinalize(d))
 };exit(0)
}

struct Sprite {let x:Double,y:Double,width:Double,height:Double,pixels:[Double]}
func sprite(_ rect:CGRect,_ mask:(Double,Double)->Double)->Sprite {
 let x=Int(rect.minX),y=Int(rect.minY),ww=Int(rect.width),hh=Int(rect.height)
 var p=[Double](repeating:0,count:ww*hh*4)
 for yy in 0..<hh {for xx in 0..<ww {
  let px=Double(x+xx),py=Double(y+yy),i=(yy*ww+xx)*4
  let a=mask(px,py)
  for c in 0..<3 {p[i+c]=sample(original,px,py,c)};p[i+3]=a
 }}
 return Sprite(x:Double(x),y:Double(y),width:Double(ww),height:Double(hh),pixels:p)
}
func diff(_ x:Double,_ y:Double)->Double {(0..<3).reduce(0){$0+abs(sample(original,x,y,$1)-sample(plate,x,y,$1))}}
let rayOutline:[Pt]=[(104,421),(143,395),(179,374),(200,357),(216,332),(204,299),(179,270),(151,253),(163,249),(197,255),(232,271),(275,300),(309,314),(343,319),(359,311),(379,315),(395,328),(414,333),(431,331),(450,335),(465,341),(469,351),(461,364),(444,370),(426,368),(411,359),(392,361),(374,372),(350,390),(337,398),(310,403),(287,408),(262,411),(238,411),(215,414),(192,410),(179,398),(156,408)]
let ray=sprite(CGRect(x:99,y:244,width:378,height:186)){x,y in
 let inside=polygon(x,y,rayOutline)
 return inside ? 1:0
}
let fishA=sprite(CGRect(x:710,y:500,width:124,height:49)){x,y in
 let body:[Pt]=[(715,532),(724,521),(746,514),(771,509),(795,510),(805,516),(819,507),(831,500),(832,503),(822,517),(833,519),(823,523),(812,522),(801,526),(784,536),(758,540),(735,539),(723,536)]
 return polygon(x,y,body) ? 1:0
}
let fishB=sprite(CGRect(x:579,y:581,width:111,height:47)){x,y in
 let body:[Pt]=[(584,606),(595,598),(616,594),(638,591),(654,594),(672,586),(674,590),(665,603),(686,615),(681,617),(663,610),(646,619),(621,622),(603,618),(589,613)]
 return polygon(x,y,body) ? 1:0
}
// Translucent jellyfish: subtract their locally blue backing, retaining original painted texture.
let jellyRects=[CGRect(x:674,y:910,width:43,height:88),CGRect(x:702,y:935,width:54,height:92),CGRect(x:761,y:910,width:62,height:104),CGRect(x:830,y:938,width:48,height:89),CGRect(x:869,y:913,width:30,height:87)]
let jellies=jellyRects.map {r in sprite(r){x,y in
 let red=sample(original,x,y,0),green=sample(original,x,y,1),blue=sample(original,x,y,2)
 return clamp((red-green*0.8-18)/50)*clamp((blue-95)/60)*clamp((diff(x,y)-12)/28)
}}
// Original connected forearm, wrist, pencil and sleeve; the shoulder stays anchored.
let armShape:[Pt]=[(115,1449),(133,1456),(144,1476),(151,1476),(158,1466),(165,1468),(166,1480),(174,1488),(174,1502),(164,1509),(155,1535),(139,1543),(124,1533),(120,1513),(109,1492)]
let arm=sprite(CGRect(x:104,y:1445,width:78,height:104)){x,y in polygon(x,y,armShape) ? 1:0}

// Only these polygons permit rear-tank animals. Foreground equipment is an occluder.
let rearWater:[Pt]=[(0,145),(899,194),(899,633),(777,633),(776,686),(724,687),(722,718),(669,723),(658,803),(610,804),(609,884),(520,884),(518,924),(307,925),(307,906),(0,908)]
let leftWater:[Pt]=[(3,983),(281,955),(279,1090),(3,1169)]
let jellyWater:[Pt]=[(642,914),(899,914),(899,1020),(646,1020)]
let rearMask=(0..<w*h).map {i in polygon(Double(i%w)/sx,Double(i/w)/sy,rearWater)}
let leftMask=(0..<w*h).map {i in polygon(Double(i%w)/sx,Double(i/w)/sy,leftWater)}
let jellyMask=(0..<w*h).map {i in polygon(Double(i%w)/sx,Double(i/w)/sy,jellyWater)}

func draw(_ p:inout [UInt8],_ s:Sprite,_ center:Pt,_ z:Double,_ angle:Double=0,_ flip:Double=1,_ flap:Double=0,_ kind:Int=0) {
 let radius=max(s.width,s.height)*z*0.65+12,ca=cos(angle),sa=sin(angle)
 let left=max(0,Int((center.0-radius)*sx)),right=min(w-1,Int((center.0+radius)*sx))
 let top=max(0,Int((center.1-radius)*sy)),bottom=min(h-1,Int((center.1+radius)*sy))
 guard left<=right && top<=bottom else{return}
 for y in top...bottom {for x in left...right {
  let k=y*w+x
  if kind==1 && !rearMask[k] {continue}
  if kind==2 && !leftMask[k] {continue}
  if kind==3 && !jellyMask[k] {continue}
  let dx=(Double(x)/sx-center.0)/z,dy=(Double(y)/sy-center.1)/z
  var u=(dx*ca+dy*sa)/flip+s.width/2
  var v = -dx*sa+dy*ca+s.height/2
  if kind==3 {
   u += flap*0.55*clamp((v-24)/50)
   v += flap*exp(-pow((v-18)/18,2))
  }else if flap != 0 {v -= flap*pow(abs(u-s.width*0.77)/(s.width*0.77),1.35)}
  if u<0 || v<0 || u>=s.width-1 || v>=s.height-1 {continue}
  let xx=Int(u),yy=Int(v),i=(yy*Int(s.width)+xx)*4,a=s.pixels[i+3]
  if a>0.01 {blend(&p,x,y,[s.pixels[i],s.pixels[i+1],s.pixels[i+2]],a)}
 }}
}
func dot(_ p:inout [UInt8],_ px:Double,_ py:Double,_ radius:Double,_ rgb:[Double],_ alpha:Double) {
 let xx=px*sx,yy=py*sy,r=max(0.7,radius*sx)
 for y in max(0,Int(yy-r-1))...min(h-1,max(0,Int(yy+r+1))) {for x in max(0,Int(xx-r-1))...min(w-1,max(0,Int(xx+r+1))) {
  blend(&p,x,y,rgb,alpha*clamp(r+0.5-hypot(Double(x)-xx,Double(y)-yy)))
 }}
}
func line(_ p:inout [UInt8],_ a:Pt,_ b:Pt,_ radius:Double,_ rgb:[Double],_ opacity:Double) {
 let n=max(1,Int(hypot(b.0-a.0,b.1-a.1)*sx*1.5))
 for j in 0...n {let u=Double(j)/Double(n);dot(&p,a.0+(b.0-a.0)*u,a.1+(b.1-a.1)*u,radius,rgb,opacity)}
}
// Precompute compact caustic/reflection fields so fixed beams and shelves never warp.
struct Field {let i:Int,x:Double,y:Double,weight:Double,kind:Int}
var fields:[Field]=[]
for y in 0..<h {for x in 0..<w {
 let xx=Double(x)/sx,yy=Double(y)/sy,i=(y*w+x)*4
 var weight=0.0,kind=0
 if yy>150 && yy<245 && rearMask[y*w+x] {weight=0.8;kind=1}
 else if polygon(xx,yy,[(299,1110),(507,1161),(705,1750),(403,1750),(292,1357)]) {weight=0.38;kind=2}
 else if rearMask[y*w+x] {weight=0.16;kind=0}
 else if leftMask[y*w+x] || jellyMask[y*w+x] {weight=0.22;kind=3}
 if weight>0 {fields.append(Field(i:i,x:xx,y:yy,weight:weight,kind:kind))}
}}
func animateLight(_ p:inout [UInt8],_ phase:Double) {
 for f in fields {
  if f.kind==1 {
   let edge=smooth((f.y-150)/18)*smooth((245-f.y)/18)
   let u=f.x+edge*7*sin(f.y*0.08+phase*9),v=f.y+edge*2*sin(f.x*0.045-phase*7)
   for c in 0..<3 {p[f.i+c]=UInt8(max(0,min(255,sample(plate,u,v,c))))}
  }
  let a=sin(f.x*0.035+f.y*0.016+phase*7),b=sin(f.x*0.019-f.y*0.045-phase*5)
  let glint=pow(max(0,(a+b)*0.5),5)*f.weight
  let shade=(a+b)*f.weight*0.022
  for c in 0..<3 {
   let extra=glint*(c==0 ? 11:c==1 ? 52:65)
   p[f.i+c]=UInt8(max(0,min(255,Double(p[f.i+c])*(1+shade)+extra)))
  }
 }
}
func bubbles(_ p:inout [UInt8],_ t:Double) {
 for zone in 0..<3 {
  let count=zone==0 ? 28:zone==1 ? 23:18
  for j in 0..<count {
   let q=Double(j),period=zone==0 ? 5.0:zone==1 ? 4.0:8.0
   let u=(t/period+q*0.381966).truncatingRemainder(dividingBy:1)
   var x=0.0,y=0.0,r=0.0
   if zone==0 {x=735+7*sin(q*5)+4*sin(u*tau*2+q);y=861-u*82;r=0.7+Double(j%3)*0.4}
   else if zone==1 {x=43+q.truncatingRemainder(dividingBy:4)*4+sin(u*8+q)*5;y=1132-u*126;r=0.65+Double(j%3)*0.35}
   else {x=535+sin(q*7)*8+sin(u*9+q)*5;y=790-u*475;r=0.5+Double(j%4)*0.3}
   if zone==2 && !polygon(x,y,rearWater) {continue}
   let a=smooth(u*12)*smooth((1-u)*12)*0.64
   dot(&p,x,y,r,[95,216,242],a)
   dot(&p,x-r*0.25,y-r*0.35,0.45,[193,242,251],a*0.9)
  }
 }
}
func machines(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 // Pressure needles remain inside their original dial faces.
 for (x,y,r,offset) in [(526.0,817.0,10.0,0.0),(736.0,746.0,10.0,1.6)] {
  dot(&p,x,y,r,[121,137,134],0.62)
  let a = -1.4+0.20*sin(phase*7+offset)+0.04*sin(phase*19+offset)
  line(&p,(x,y),(x+cos(a)*r*0.72,y+sin(a)*r*0.72),0.85,[20,36,43],0.95)
  dot(&p,x,y,1.3,[35,43,47],1)
 }
 // Fan blades rotate within a fixed front grille, not the pump body.
 let cx=754.0,cy=1419.0
 for j in 0..<4 {let a=phase*56+Double(j)*tau/4
  line(&p,(cx+cos(a)*3,cy+sin(a)*4),(cx+cos(a+0.3)*12,cy+sin(a+0.3)*15),2.0,[23,41,51],0.55)
 }
 for (x,y,o) in [(714.0,862.0,0.4),(719.0,869.0,2.4),(768.0,904.0,4.6)] {
  let a=0.35+0.45*pow(max(0,sin(phase*Double(Int(o)+5)+o)),3)
  dot(&p,x,y,1.8,[95,224,134],a)
 }
 // Subtle vibration limited to a flexible hose section.
 let bend=0.7*sin(phase*80)
 line(&p,(739,1502),(747+bend,1525),1.1,[25,45,53],0.6)
 // Small recording instrument on the existing desk box: rolling paper and a tracing pen.
 for y in Int(790*sy)...Int(831*sy) {for x in Int(566*sx)...Int(590*sx) {
  let px=Double(x)/sx,py=Double(y)/sy
  let feed=smooth((t-24)/0.9)*7
  blend(&p,x,y,[114,116,98],0.67)
  if Int(py+feed)%7==0 {blend(&p,x,y,[69,84,82],0.50)}
  let trace=578+3*sin((py+feed)*tau/7)
  if abs(px-trace)<0.8 {blend(&p,x,y,[31,68,73],0.80)}
 }}
}
func keeper(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 let page=smooth((t-27.0)/0.6)*smooth((29.2-t)/0.7)
 let look=smooth((t-16.5)/0.9)*smooth((21.0-t)/0.9)
 // Sleeve is pinned at the shoulder; motion grows gradually toward the hand.
 let theta=(1-look)*(0.035*sin(phase*120)+0.048*sin(phase*16)) - page*0.17
 let pivot:Pt=(123,1462),ca=cos(theta),sa=sin(theta)
 let c:Pt=(arm.x+arm.width/2,arm.y+arm.height/2)
 let target:Pt=(pivot.0+(c.0-pivot.0)*ca-(c.1-pivot.1)*sa,pivot.1+(c.0-pivot.0)*sa+(c.1-pivot.1)*ca)
 draw(&p,arm,target,1,theta)
 // Page lifts from the bound seam, follows a continuous arc, settles on the other side.
 if page>0.01 {
  let u=clamp((t-27)/2.2),fold=sin(u*Double.pi),width=29*cos(u*Double.pi)
  let a:Pt=(167,1471),b:Pt=(176,1490),c:Pt=(176+width,1490-19*fold),d:Pt=(167+width,1471-19*fold)
  let pts=[a,b,c,d]
  for y in Int(1447*sy)...Int(1501*sy) {for x in Int(133*sx)...Int(204*sx) {
   let px=Double(x)/sx,py=Double(y)/sy
   if polygon(px,py,pts) {blend(&p,x,y,[200,182,138],min(1,page*2))}
  }}
  line(&p,a,d,0.7,[230,210,161],page)
 }
 // A restrained head lift: resample only the original hair/head silhouette, not its surrounding air.
 let head:[Pt]=[(60,1388),(67,1372),(77,1363),(94,1363),(109,1369),(130,1375),(139,1393),(143,1411),(137,1426),(131,1440),(117,1444),(107,1434),(91,1432),(78,1421),(65,1417)]
 if look>0 {
  for y in Int(1360*sy)...Int(1447*sy) {for x in Int(56*sx)...Int(147*sx) {
   let px=Double(x)/sx,py=Double(y)/sy
   if polygon(px,py,head) {
    let amount=look*clamp((py-1360)/18)*clamp((1445-py)/18)
    let xx=px+amount*1.8,yy=py+amount*2.0
    blend(&p,x,y,(0..<3).map{sample(original,xx,yy,$0)},1)
   }
  }}
 }
}
func frame(_ f:Int)->[UInt8] {
 let t=Double(f%n)/Double(fps),phase=tau*t/40
 var p=base
 animateLight(&p,phase)
 // Return outlet is mounted to the upper service platform. Its stream never breaks into droplets.
 line(&p,(846,149),(846,180),5,[20,44,56],1)
 line(&p,(846,180),(826,180),5,[20,44,56],1)
 line(&p,(844,150),(844,178),1,[65,99,112],0.75)
 line(&p,(842,178),(826,178),1,[65,99,112],0.75)
 for j in 0..<38 {
  let y=184+Double(j),x=825+1.4*sin(Double(j)*0.15+phase*120)
  let a=0.55+0.25*sin(Double(j)*0.8-phase*160)
  dot(&p,x,y,2.0,[69,192,221],0.65)
  dot(&p,x-0.5,y,0.8,[153,231,244],a)
 }
 for j in 0..<13 {
  let a=Double(j)*2.4+phase*5,r=9+3*sin(phase*11+Double(j))
  dot(&p,825+cos(a)*r,221+sin(a)*r*0.25,1,[112,222,241],0.44)
 }
 // Rooted aquatic foliage bends more at the tips; the surrounding glass never moves.
 for y in Int(986*sy)...Int(1100*sy) {for x in Int(196*sx)...Int(260*sx) {
  let px=Double(x)/sx,py=Double(y)/sy
  let edge=smooth((px-196)/12)*smooth((260-px)/12)*smooth((py-986)/12)*smooth((1100-py)/12)
  let bend=edge*pow(clamp((1095-py)/100),1.5)*5*sin(phase*7+py*0.018)
  blend(&p,x,y,(0..<3).map{sample(plate,px+bend,py,$0)},edge)
 }}
 // Fish remain inside the rear-water mask: the foreground columns, tanks and pipes occlude them.
 for group in 0..<3 {
  let g=Double(group),theta=phase*(group==1 ? 2:1)+g*2.1
  let cx=440+260*sin(theta),cy=group==0 ? 400+80*cos(theta):group==1 ? 580+75*sin(theta):290+55*cos(theta)
  let direction=cos(theta)>=0 ? 1.0:-1.0
  for j in 0..<47 {
   let q=Double(j),radius=sqrt((q+1)/48),spread=1+0.12*sin(phase*3+g)
   let x=cx+sin(q*2.399)*radius*121*spread+sin(phase*4+q)*3,y=cy+cos(q*2.399)*radius*43+sin(phase*7+q)*4
   let z=0.19+Double(j%4)*0.018
   draw(&p,j%2==0 ? fishA:fishB,(x,y),z,0,-direction,0,1)
  }
 }
 for j in 0..<5 {
  let q=Double(j),theta=phase+q*1.25
  draw(&p,j%2==0 ? fishA:fishB,(450+340*sin(theta),475+q*53+18*cos(phase*2+q)),0.48+q*0.035,0,cos(theta)>=0 ? -1:1,2*sin(phase*23+q),1)
 }
 // Slow 40-second closed route. The body turns edge-on before reversing direction.
 let theta=phase-0.60,heading=cos(theta),depth=0.82+0.14*cos(theta)
 let rayX=448+240*sin(theta),rayY=350+105*cos(theta)
 let facing=(heading>=0 ? 1.0:-1.0)*max(0.11,abs(heading))
 draw(&p,ray,(rayX,rayY),depth,0.045*sin(theta),facing,19*sin(phase*10),1)
 for j in 0..<17 {
  let q=Double(j),theta=phase*Double(j%2+2)+q*0.67
  draw(&p,fishA,(137+103*sin(theta),1032+Double(j%5)*19+6*sin(theta*2)),0.10+Double(j%3)*0.020,0,cos(theta)>=0 ? -1:1,0,2)
 }
 for j in jellies.indices {
  let s=jellies[j],q=Double(j),pulse=sin(phase*Double(9+j)+q)
  draw(&p,s,(s.x+s.width/2+8*sin(phase*2+q),s.y+s.height/2+9*sin(phase*Double(j%2+2)+q)),0.94+0.08*pulse,0,1,4*sin(phase*Double(9+j)+q+0.7),3)
 }
 bubbles(&p,t)
 machines(&p,t,phase)
 keeper(&p,t,phase)
 // Caustic shadow follows the nearest part of the ray's lap, not a full-screen brightness pulse.
 let shadow=pow(max(0,cos(theta)),7)*0.13
 if shadow>0.002 {for y in Int(1190*sy)..<h {for x in Int(280*sx)..<min(w,Int(715*sx)) {
  let px=Double(x)/sx,py=Double(y)/sy
  let a=shadow*exp(-pow((px-(rayX+70))/155,2)-pow((py-1450)/230,2))
  blend(&p,x,y,[6,18,29],a)
 }}}
 return p
}

// Stable global palette + transparent delta frames avoids flickering static artwork.
struct Bin {let r:Int,g:Int,b:Int,count:Int}
var histogram:[Int:Int]=[:]
for y in stride(from:0,to:h,by:2) {for x in stride(from:0,to:w,by:2) {
 let i=(y*w+x)*4,key=(Int(base[i])>>3)<<10 | (Int(base[i+1])>>3)<<5 | Int(base[i+2])>>3
 histogram[key,default:0]+=1
}}
var boxes=[histogram.map {key,count in Bin(r:((key>>10)&31)*8+4,g:((key>>5)&31)*8+4,b:(key&31)*8+4,count:count)}]
func spread(_ b:[Bin])->(Int,Int) {
 let ranges=[b.map(\.r).max()!-b.map(\.r).min()!,b.map(\.g).max()!-b.map(\.g).min()!,b.map(\.b).max()!-b.map(\.b).min()!]
 let axis=ranges.enumerated().max(by:{$0.element<$1.element})!.offset;return(axis,ranges[axis])
}
while boxes.count<255 {
 guard let idx=boxes.indices.filter({boxes[$0].count>1}).max(by:{Double(spread(boxes[$0]).1)*sqrt(Double(boxes[$0].reduce(0){$0+$1.count})) < Double(spread(boxes[$1]).1)*sqrt(Double(boxes[$1].reduce(0){$0+$1.count}))}) else{break}
 let axis=spread(boxes[idx]).0,ordered=boxes.remove(at:idx).sorted{a,b in (axis==0 ? a.r:axis==1 ? a.g:a.b)<(axis==0 ? b.r:axis==1 ? b.g:b.b)}
 let total=ordered.reduce(0){$0+$1.count};var sum=0,cut=1
 for j in 0..<(ordered.count-1) {sum+=ordered[j].count;cut=j+1;if sum>=total/2{break}}
 boxes.append(Array(ordered[..<cut]));boxes.append(Array(ordered[cut...]))
}
var palette:[[Int]]=[[0,0,0]]+boxes.map{b in let total=b.reduce(0){$0+$1.count};return [b.reduce(0){$0+$1.r*$1.count}/total,b.reduce(0){$0+$1.g*$1.count}/total,b.reduce(0){$0+$1.b*$1.count}/total]}
while palette.count<256 {palette.append(palette.last!)}
var cache=[Int](repeating:-1,count:32768)
func index(_ r:UInt8,_ g:UInt8,_ b:UInt8)->UInt8 {
 let key=(Int(r)>>3)<<10 | (Int(g)>>3)<<5 | Int(b)>>3
 if cache[key]>=0{return UInt8(cache[key])}
 let rr=((key>>10)&31)*8+4,gg=((key>>5)&31)*8+4,bb=(key&31)*8+4
 var best=1,distance=Int.max
 for j in 1..<256 {let dr=palette[j][0]-rr,dg=palette[j][1]-gg,db=palette[j][2]-bb,d=dr*dr*2+dg*dg*3+db*db*2
  if d<distance {distance=d;best=j}
 };cache[key]=best;return UInt8(best)
}
func lzw(_ bytes:[UInt8])->[UInt8] {
 var out:[UInt8]=[],acc=0,bits=0
 func emit(_ c:Int){acc |= c<<bits;bits+=9;while bits>=8{out.append(UInt8(acc&255));acc >>= 8;bits-=8}}
 var table:[Int:Int]=[:],next=258,prefix=Int(bytes[0]);emit(256)
 for v in bytes.dropFirst() {let b=Int(v),key=(prefix<<8)|b
  if let code=table[key] {prefix=code}else{emit(prefix);table[key]=next;next+=1;prefix=b;if next>=500{emit(256);table.removeAll(keepingCapacity:true);next=258}}
 };emit(prefix);emit(257);if bits>0{out.append(UInt8(acc&255))};return out
}
let previewFrames=[0,100,200,330,400,550,650,790]
if CommandLine.arguments.contains("--preview") {
 for f in previewFrames {png(frame(f),"preview-\(f).png")}
 print("Preview frames ready");exit(0)
}
var gif=Data("GIF89a".utf8)
func byte(_ x:Int){gif.append(UInt8(x))}
func word(_ x:Int){byte(x&255);byte((x>>8)&255)}
word(w);word(h);byte(0xF7);byte(0);byte(0)
for c in palette {for v in c{byte(v)}}
gif.append(contentsOf:[0x21,0xFF,11]);gif.append(Data("NETSCAPE2.0".utf8));gif.append(contentsOf:[3,1,0,0,0])
var previous=[UInt8](repeating:0,count:w*h)
for f in 0..<(CommandLine.arguments.contains("--verify") ? 0:n) {
 let p=frame(f);var indices=[UInt8]();indices.reserveCapacity(w*h)
 for k in 0..<w*h {let i=k*4,v=index(p[i],p[i+1],p[i+2]);indices.append(f>0 && previous[k]==v ? 0:v);previous[k]=v}
 gif.append(contentsOf:[0x21,0xF9,4,UInt8(f==0 ? 4:5),5,0,0,0,0x2C]);word(0);word(0);word(w);word(h);byte(0);byte(8)
 let bytes=lzw(indices)
 for a in stride(from:0,to:bytes.count,by:255){let b=min(a+255,bytes.count);byte(b-a);gif.append(contentsOf:bytes[a..<b])};byte(0)
 if previewFrames.contains(f) {png(p,"preview-\(f).png")}
 if f%50==0 {print("Rendered \(f)/\(n)");fflush(stdout)}
}
byte(0x3B)
let out=folder.appendingPathComponent("rank-5-aquarium-v1.gif")
if CommandLine.arguments.contains("--verify") {gif=try Data(contentsOf:out)}else{try gif.write(to:out)}
let check=CGImageSourceCreateWithURL(out as CFURL,nil)!
precondition(CGImageSourceGetCount(check)==n)
var seconds=0.0
for i in 0..<n {let props=CGImageSourceCopyPropertiesAtIndex(check,i,nil)! as NSDictionary,g=props[kCGImagePropertyGIFDictionary] as! NSDictionary
 seconds += (g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as! Double)
}
precondition(abs(seconds-40)<0.001)
precondition(CGImageSourceCreateImageAtIndex(check,n-1,nil) != nil)
precondition(frame(0)==frame(n),"All motions must close at 40 seconds")
let still=frame(0),moving=frame(37)
var regions:[String:Int]=[:]
for (label,r) in [("writing",CGRect(x:110,y:1450,width:75,height:100)),("pump",CGRect(x:735,y:1399,width:38,height:41)),("smallTank",CGRect(x:8,y:990,width:260,height:145)),("jellyfish",CGRect(x:645,y:918,width:250,height:100)),("mainTank",CGRect(x:70,y:270,width:570,height:320))] {
 var count=0
 for y in Int(r.minY*sy)..<Int(r.maxY*sy) {for x in Int(r.minX*sx)..<Int(r.maxX*sx) {
  let i=(y*w+x)*4
  if (0..<3).reduce(0,{$0+abs(Int(still[i+$1])-Int(moving[i+$1]))})>12 {count+=1}
 }}
 precondition(count>5,"Frozen region: \(label)")
 regions[label]=count
}
let first=frame(0),last=frame(n-1),neighbor=frame(1)
func difference(_ a:[UInt8],_ b:[UInt8])->Double {
 zip(a,b).reduce(0.0){$0+abs(Double($1.0)-Double($1.1))}/Double(a.count)
}
let seam=difference(first,last),step=difference(first,neighbor)
precondition(seam<max(1.5,step*2.5),"Visible jump at loop boundary")
let report:[String:Any]=["frames":n,"durationSeconds":seconds,"bytes":gif.count,"changedPixelsByRegion":regions,"loopSeamMeanDifference":seam,"normalFrameMeanDifference":step]
try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:folder.appendingPathComponent("verification.json"))
print("Verified \(w)x\(h), \(n) frames, \(seconds) s, seamless periodic state, \(gif.count) bytes")
print(out.path)
