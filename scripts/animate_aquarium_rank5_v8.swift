import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Registered layers, not full-frame image warps. Coordinates use the 899 x 1750 concept.
let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v6")
let outputFolder=folder.deletingLastPathComponent().appendingPathComponent("rank-5-v8")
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
let original=load("../rank-5-v1/rank-5-world.png",sw,sh)
let oldPlate=load("../rank-5-v3/cleanplate-v3-pixel.png",sw,sh),mugRemoved=load("../rank-5-v4/mug-removed.png",sw,sh)
// Replace only the old mug, retaining the established pixel artwork everywhere else.
let plate:[UInt8] = {
 var p=oldPlate
 for y in 1451..<1510 {for x in 234..<291 {
  let a=smooth(Double(min(x-234,290-x))/4)*smooth(Double(min(y-1451,1509-y))/4)
  let i=(y*sw+x)*4
  for c in 0..<3 {p[i+c]=UInt8(Double(p[i+c])*(1-a)+Double(mugRemoved[i+c])*a)}
 }}
 return p
}()
func resize(_ p:[UInt8],_ iw:Int,_ ih:Int,_ ow:Int,_ oh:Int)->[UInt8] {
 let im=CGImage(width:iw,height:ih,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:iw*4,space:cs,bitmapInfo:CGBitmapInfo(rawValue:bi),provider:CGDataProvider(data:Data(p) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
 var out=[UInt8](repeating:0,count:ow*oh*4)
 out.withUnsafeMutableBytes {b in let ctx=CGContext(data:b.baseAddress,width:ow,height:oh,bitsPerComponent:8,bytesPerRow:ow*4,space:cs,bitmapInfo:bi)!;ctx.interpolationQuality = .high;ctx.draw(im,in:CGRect(x:0,y:0,width:ow,height:oh))}
 return out
}
let base=resize(plate,sw,sh,w,h)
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
 let dest=CGImageDestinationCreateWithURL(outputFolder.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(dest,image(p,ww,hh),nil);precondition(CGImageDestinationFinalize(dest))
}
if CommandLine.arguments.contains("--inspect") {
 let im=image(original,sw,sh)
 for (name,rect) in [("keeper-crop.png",CGRect(x:30,y:1350,width:210,height:330)),("ray-crop.png",CGRect(x:85,y:235,width:400,height:210)),("jelly-crop.png",CGRect(x:620,y:905,width:279,height:140)),("fish-crop.png",CGRect(x:710,y:500,width:124,height:49)),("machines-crop.png",CGRect(x:484,y:680,width:340,height:210))] {
  let crop=im.cropping(to:rect)!,d=CGImageDestinationCreateWithURL(outputFolder.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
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
func capsuleDistance(_ x:Double,_ y:Double,_ a:Pt,_ b:Pt)->Double {
 let dx=b.0-a.0,dy=b.1-a.1,u=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
 return hypot(x-a.0-u*dx,y-a.1-u*dy)
}
let machinePolys:[[Pt]]=[
 [(532,746),(544,732),(562,724),(600,727),(619,742),(630,960),(531,960)],
 [(637,772),(647,754),(680,747),(708,757),(721,774),(723,944),(637,944)],
 [(713,777),(781,777),(781,890),(713,890)],
 [(781,804),(899,804),(899,927),(781,927)]
]
let pipeSegments:[(Pt,Pt,Double)]=[
 ((724,641),(899,641),12),((724,641),(724,734),13),
 ((508,720),(508,798),9),((508,717),(596,717),9),
 ((609,691),(720,691),10),((609,691),(609,732),10),
 ((800,647),(800,807),6),((834,744),(899,744),10),((834,744),(834,858),10),
 ((472,907),(472,871),8),((472,871),(509,871),8),((508,827),(508,925),9)
]
func foreground(_ x:Double,_ y:Double)->Bool {
 if machinePolys.contains(where:{polygon(x,y,$0)}) {return true}
 if pipeSegments.contains(where:{capsuleDistance(x,y,$0.0,$0.1)<$0.2+2.5}) {return true}
 if hypot(x-506,y-812)<19 || hypot(x-724,y-747)<20 {return true}
 return false
}
let rearWater:[Pt]=[(0,220),(899,220),(899,903),(0,903)]
let leftWater:[Pt]=[(3,983),(281,955),(279,1090),(3,1169)]
let jellyWater:[Pt]=[(642,914),(899,914),(899,1020),(646,1020)]
let rearMask=(0..<w*h).map {i in polygon(Double(i%w)/sx,Double(i/w)/sy,rearWater) && !foreground(Double(i%w)/sx,Double(i/w)/sy)}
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
   if zone==2 && (!polygon(x,y,rearWater) || foreground(x,y)) {continue}
   let a=smooth(u*12)*smooth((1-u)*12)*0.64
   dot(&p,x,y,r,[95,216,242],a)
   dot(&p,x-r*0.25,y-r*0.35,0.45,[193,242,251],a*0.9)
  }
 }
}
// V2: registered transparent key poses, optical-flow interpolation, detailed occlusion.
let assetFolder=folder.deletingLastPathComponent().appendingPathComponent("rank-5-v2")
let side=224
struct Texture {
 let p:[UInt8],width:Int,height:Int
 init(p:[UInt8],width:Int=side,height:Int=side){self.p=p;self.width=width;self.height=height}
}
func texture(_ type:String,_ id:Int)->Texture {Texture(p:Array(try! Data(contentsOf:assetFolder.appendingPathComponent("\(type)-\(id).rgba"))))}
let keeperTextures=(0..<8).map{texture("keeper",$0)},rayTextures=(0..<8).map{texture("ray",$0)},fishTextures=(0..<8).map{texture("fish",$0)}
let v4Assets=folder.deletingLastPathComponent().appendingPathComponent("rank-5-v4")
let oceanTextures=(0..<8).map {Texture(p:Array(try! Data(contentsOf:v4Assets.appendingPathComponent("ocean-\($0).rgba"))))}
let coffeeTextures=(0..<7).map {Texture(p:Array(try! Data(contentsOf:v4Assets.appendingPathComponent("coffee-\($0).rgba"))),width:256,height:224)}
let turnTextures=(0..<12).map {Texture(p:Array(try! Data(contentsOf:folder.appendingPathComponent("rayturn-\($0).rgba"))),width:256,height:256)}
var flowCache:[String:[Float]]=[:]
for a in 0..<11 {for (u,v) in [(a,a+1),(a+1,a)] {
 let key="rayturn-flow-\(u)-\(v)"
 let data=try! Data(contentsOf:folder.appendingPathComponent("\(key).f32"))
 flowCache[key]=data.withUnsafeBytes{Array($0.bindMemory(to:Float.self))}
}}
for a in 0..<7 {for b in 0..<7 where a != b {
 let key="coffee-flow-\(a)-\(b)"
 if let data=try? Data(contentsOf:v4Assets.appendingPathComponent("\(key).f32")){flowCache[key]=data.withUnsafeBytes{Array($0.bindMemory(to:Float.self))}}
}}
for type in ["keeper","ray"] {for a in 0..<8 {for b in 0..<8 where a != b {
 let key="\(type)-flow-\(a)-\(b)",url=assetFolder.appendingPathComponent("\(key).f32")
 if let data=try? Data(contentsOf:url) {flowCache[key]=data.withUnsafeBytes{Array($0.bindMemory(to:Float.self))}}
}}}
func tex(_ s:Texture,_ x:Double,_ y:Double,_ c:Int)->Double {
 guard x>=0,y>=0,x<Double(s.width-1),y<Double(s.height-1) else{return 0}
 let ix=Int(x),iy=Int(y),fx=x-Double(ix),fy=y-Double(iy),i=(iy*s.width+ix)*4+c
 return (Double(s.p[i])*(1-fx)*(1-fy)+Double(s.p[i+4])*fx*(1-fy)+Double(s.p[i+s.width*4])*(1-fx)*fy+Double(s.p[i+s.width*4+4])*fx*fy)/255
}
func vector(_ f:[Float],_ x:Double,_ y:Double,_ width:Int,_ height:Int)->Pt {
 guard x>=0,y>=0,x<Double(width),y<Double(height) else{return(0,0)}
 let i=(Int(y)*width+Int(x))*2;return(Double(f[i]),Double(f[i+1]))
}
func smoothVector(_ f:[Float],_ x:Double,_ y:Double)->Pt {
 guard x>=0,y>=0,x<255,y<255 else{return(0,0)}
 let ix=Int(x),iy=Int(y),fx=x-Double(ix),fy=y-Double(iy),i=(iy*256+ix)*2
 func sample(_ c:Int)->Double {
  Double(f[i+c])*(1-fx)*(1-fy)+Double(f[i+2+c])*fx*(1-fy)+Double(f[i+512+c])*(1-fx)*fy+Double(f[i+514+c])*fx*fy
 }
 return(sample(0),sample(1))
}
// Match the mouth and outer fin contours across the separate yaw drawings.
// This keeps thin fins opaque while the anatomy changes from a side view to a front view.
let rayMouths:[Pt]=[(193,133),(194,133),(191,132),(180,135),(155,135),(133,135),(94,135),(69,135),(66,135),(68,135),(60,135),(61,135)]
let rayContours:[[Double]]=turnTextures.enumerated().map {j,texture in
 let center=rayMouths[j]
 var radii=[Double](repeating:1,count:360)
 for a in 0..<360 {
  let angle=Double(a)/360*tau,c=cos(angle),s=sin(angle)
  for r in stride(from:1.0,through:270.0,by:0.75) {
   let x=center.0+c*r,y=center.1+s*r
   if x<0 || y<0 || x>=255 || y>=255 {break}
   if tex(texture,x,y,3)>0.24 {radii[a]=r}
  }
 }
 var smoothed=radii
 for a in 0..<360 {
  var total=radii[a]*2
  total += radii[(a+358)%360]
  total += radii[(a+359)%360]
  total += radii[(a+1)%360]
  total += radii[(a+2)%360]
  smoothed[a]=total/6
 }
 return smoothed
}
func radius(_ j:Int,_ angle:Double)->Double {
 let p=(angle/tau+1).truncatingRemainder(dividingBy:1)*360,i=Int(p)%360,u=p-Double(Int(p))
 return rayContours[j][i]*(1-u)+rayContours[j][(i+1)%360]*u
}
let rayMotionTextures:[Texture]=(0...120).map {step in
 let position=Double(step)*11/120,a=min(11,Int(position)),b=min(11,a+1),u=position-Double(a)
 if a==b || u<0.000001 {return turnTextures[a]}
 let ta=turnTextures[a],tb=turnTextures[b],ca=rayMouths[a],cb=rayMouths[b]
 let center=(ca.0*(1-u)+cb.0*u,ca.1*(1-u)+cb.1*u)
 var out=[UInt8](repeating:0,count:256*256*4)
 for y in 0..<256 {for x in 0..<256 {
  let dx=Double(x)-center.0,dy=Double(y)-center.1,angle=atan2(dy,dx)
  let ra=radius(a,angle),rb=radius(b,angle),r=ra*(1-u)+rb*u
  let ax=ca.0+dx*ra/r,ay=ca.1+dy*ra/r,bx=cb.0+dx*rb/r,by=cb.1+dy*rb/r
  let alpha=tex(ta,ax,ay,3)*(1-u)+tex(tb,bx,by,3)*u
  if alpha<0.035 {continue}
  let i=(y*256+x)*4
  for c in 0..<3 {let v=tex(ta,ax,ay,c)*(1-u)+tex(tb,bx,by,c)*u;out[i+c]=UInt8(max(0,min(255,v*255)))}
  out[i+3]=UInt8(max(0,min(255,alpha*255)))
 }}
 return Texture(p:out,width:256,height:256)
}
func drawPose(_ p:inout [UInt8],_ type:String,_ a:Int,_ b:Int,_ amount:Double,_ root:Pt,_ z:Double,_ anchor:Pt,_ xscale:Double=1,_ angle:Double=0,_ kind:Int=0,_ fog:Double=0) {
 let textures=type=="keeper" ? keeperTextures:type=="coffee" ? coffeeTextures:type=="ray" ? rayTextures:type=="raymotion" ? rayMotionTextures:type=="rayturn" ? turnTextures:type=="ocean" ? oceanTextures:fishTextures
 let isPerson=type=="keeper" || type=="coffee",isFish=type=="fish" || type=="ocean"
 let ta=textures[a],tb=textures[b],u=clamp(amount),flow=flowCache["\(type)-flow-\(a)-\(b)"],back=flowCache["\(type)-flow-\(b)-\(a)"]
 let reach=Double(max(ta.width,ta.height))*z*(type=="raymotion" ? 0.57:1.25),ca=cos(angle),sa=sin(angle)
 let l=max(0,Int((root.0-reach)*sx)),r=min(w-1,Int((root.0+reach)*sx)),top=max(0,Int((root.1-reach)*sy)),bot=min(h-1,Int((root.1+reach)*sy))
 guard l<=r,top<=bot else{return}
 for y in top...bot {for x in l...r {
  let k=y*w+x
  if kind==1 && !rearMask[k] {continue};if kind==2 && !leftMask[k] {continue}
  let px=(Double(x)/sx-root.0)/z,py=(Double(y)/sy-root.1)/z
  var xx=(px*ca+py*sa)/xscale+anchor.0,yy = -px*sa+py*ca+anchor.1
  // Extend the jacket hem toward the original seated hips without moving hands or head.
  if isPerson && yy>190 {yy=190+(yy-190)/1.8}
  if isPerson {
   let d=pow((xx-170)/25,2)+pow((yy-174)/24,2),weight=exp(-d*2)*clamp((xx-128)/35)
   xx -= currentStroke*1.1*weight;yy -= currentStroke*0.5*weight
  }
  if type=="raymotion" {
   // Deform only the flexible fin and trailing tail; the thick central body is stable.
   let fin=smooth((119-yy)/62)*smooth((abs(xx-128)-12)/60)
   yy -= currentRayWing*fin
   let trailing=smooth((yy-142)/28)*smooth((abs(xx-128)-45)/55)
   yy += 2.1*sin(currentRayPhase*2+xx*0.037)*trailing
  }
  if isFish {yy += 2.2*sin((xx/Double(side))*3.8+Double(a)*0.4+u*6.28)*pow(clamp((95-xx)/95),1.6)}
  if xx<0 || yy<0 || xx>=Double(ta.width-1) || yy>=Double(ta.height-1){continue}
  var ax=xx,ay=yy,bx=xx,by=yy
  if a != b,let f=flow,let rev=back {let v=vector(f,xx,yy,ta.width,ta.height),q=vector(rev,xx,yy,ta.width,ta.height);ax-=v.0*u;ay-=v.1*u;bx-=q.0*(1-u);by-=q.1*(1-u)}
  let aa=tex(ta,ax,ay,3),ab=tex(tb,bx,by,3)
  let motionWeight:Double
  if type=="ray" {motionWeight=smooth((145-xx)/25)}
  else if type=="keeper" {motionWeight=1}
  else {motionWeight=1}
  let fixed=type=="ray" ? rayTextures[0]:keeperTextures[0]
  let stableAlpha=isFish ? 0:tex(fixed,xx,yy,3)
  let alpha=(aa*(1-u)+ab*u)*motionWeight+stableAlpha*(1-motionWeight)
  if alpha<0.035 {continue}
  var rgb=[Double](repeating:0,count:3)
  for c in 0..<3 {
   let dynamic=tex(ta,ax,ay,c)*(1-u)+tex(tb,bx,by,c)*u
   let stable=isFish ? 0:tex(fixed,xx,yy,c)
   let v=(dynamic*motionWeight+stable*(1-motionWeight))/alpha*255
   rgb[c]=v*(1-fog)+[5.0,65.0,126.0][c]*fog
  }
  blend(&p,x,y,rgb,alpha)
 }}
}
// Each rear fish follows a one-way route. Wraps occur entirely outside the glass view.
// A monotone time map changes speed continuously, including quiet pauses, without an orbit.
func random(_ i:Int,_ salt:Int)->Double {
 var x=UInt64(truncatingIfNeeded:i*92821+salt*68917+1237)
 x=(x ^ (x>>13)) &* 1274126177;x ^= x>>16
 return Double(x%100000)/100000
}
func driftProgress(_ u:Double,_ seed:Int)->Double {
 let times:[Double]=[0.0,0.16+0.05*random(seed,2),0.41+0.04*random(seed,3),0.67+0.04*random(seed,4),1.0]
 let positions:[Double]=[0.0,0.22+0.05*random(seed,5),0.27+0.05*random(seed,6),0.70+0.03*random(seed,7),1.0]
 var slopes=[Double](repeating:0,count:5)
 var delta=[Double](repeating:0,count:4)
 for j in 0..<4 {let dy=positions[j+1]-positions[j],dt=times[j+1]-times[j];delta[j]=dy/dt}
 slopes[0]=(delta[0]+delta[3])*0.5;slopes[4]=slopes[0]
 for j in 1..<4 {slopes[j]=2/(1/delta[j-1]+1/delta[j])}
 for j in 0..<4 where u<=times[j+1] {
  let span=times[j+1]-times[j],t=(u-times[j])/span,t2=t*t,t3=t2*t
  return (2*t3-3*t2+1)*positions[j]+(t3-2*t2+t)*span*slopes[j]+(-2*t3+3*t2)*positions[j+1]+(t3-t2)*span*slopes[j+1]
 };return 1
}
struct FishRoute {let point:Pt,direction:Double,tail:Double,size:Double}
func route(_ id:Int,_ t:Double,_ small:Bool=false)->FishRoute {
 let phase=random(id,8),raw=(t/40+phase).truncatingRemainder(dividingBy:1)
 if small {
  // A pause at the planted ends precedes a turn; no fish follows a circular track.
  let u=(t/20+phase).truncatingRemainder(dividingBy:1),half=u<0.5 ? u*2:(u-0.5)*2
  let progress=smooth(clamp((half-0.10)/0.80)),direction=u<0.5 ? 1.0:-1.0
  let x=direction>0 ? 29+218*progress:247-218*progress
  return .init(point:(x,1023+random(id,9)*65+3*sin(tau*t/40*Double(id%3+1)+phase*tau)),direction:direction,tail:t*Double(19+id%7)/40+phase*10,size:0.12+random(id,10)*0.045)
 }
 let progress=driftProgress(raw,id),direction=random(id,11)>0.5 ? 1.0:-1.0
 let x=direction>0 ? -180+1260*progress:1080-1260*progress
 let y=270+random(id,12)*420+8*sin(tau*t/40*Double(id%3+1)+phase*tau)
 return .init(point:(x,y),direction:direction,tail:t*Double(17+id%13)/40+phase*15,size:0.18+random(id,14)*0.07)
}
func stroke(_ t:Double)->Double {
 let actions:[(Double,Double,Double)]=[(0.5,0.65,1),(1.5,0.70,0.9),(2.7,0.37,0.6),(4.3,0.85,1.1),(5.7,0.45,0.7),(7.6,0.7,1),(9.2,0.4,0.8),(10.0,0.9,1),(12.4,0.5,0.6),(14.1,0.8,1),(16.1,0.45,0.8),(17.2,0.42,0.7),(26.8,0.7,1),(28.1,0.4,0.7),(29.7,0.9,1),(31.3,0.5,0.8),(32.5,0.65,0.9),(34.0,0.4,0.6)]
 for (start,length,a) in actions where t>=start && t<start+length {
  let u=(t-start)/length;return a*sin(u*Double.pi)*(sin(u*Double.pi*5)+0.2*sin(u*Double.pi*11))
 };return 0
}
var currentStroke=0.0
struct State {let a:Int,b:Int,mix:Double,writing:Bool}
func keeperState(_ t:Double)->State {
 func move(_ a:Int,_ b:Int,_ start:Double,_ length:Double)->State {.init(a:a,b:b,mix:smooth((t-start)/length),writing:false)}
 if t<18 {return .init(a:0,b:0,mix:0,writing:true)}
 if t<18.7{return move(0,2,18,0.7)}
 if t<19.7{return .init(a:2,b:2,mix:0,writing:false)}
 if t<20.6{return move(2,3,19.7,0.9)}
 if t<21.8{return .init(a:3,b:3,mix:0,writing:false)}
 if t<22.5{return move(3,4,21.8,0.7)}
 if t<23.5{return move(4,5,22.5,1)}
 if t<24.2{return move(5,6,23.5,0.7)}
 if t<24.4{return .init(a:6,b:6,mix:0,writing:false)}
 if t<25.1{return move(6,0,24.4,0.7)}
 if t<36{return .init(a:0,b:0,mix:0,writing:true)}
 if t<36.9{return move(0,7,36,0.9)}
 if t<38.5{return .init(a:7,b:7,mix:0,writing:false)}
 if t<39.6{return move(7,0,38.5,1.1)}
 return .init(a:0,b:0,mix:0,writing:false)
}
let floorPoly:[Pt]=[(316,1060),(455,1060),(530,1200),(575,1345),(654,1540),(703,1750),(438,1750),(359,1550),(298,1400),(278,1235)]
let floorPixels=(0..<w*h).filter{polygon(Double($0%w)/sx,Double($0/w)/sy,floorPoly)}
struct FloorSample {let pixel:Int,u:Double,v:Double,weight:Double}
let floorSamples:[FloorSample]=floorPixels.map {k in
 let x=Double(k%w)/sx,y=Double(k/w)/sy,depth=y-860
 var edge=Double.infinity
 for i in floorPoly.indices {edge=min(edge,capsuleDistance(x,y,floorPoly[i],floorPoly[(i+1)%floorPoly.count]))}
 return .init(pixel:k,u:(x-450)*450/depth,v:220000/depth,weight:smooth(edge/17)*smooth((y-1060)/85)*(0.70+0.30*exp(-pow((x-465)/230,2))))
}
func quietReflection(_ p:inout [UInt8],_ phase:Double) {
 // Project a moving refracted-light network onto the fixed floor plane.
 // The broad pattern bends and drifts as a continuous surface, without glitter particles.
 let loX = -12,hiX=12,loY = -5,hiY=28,cols=hiX-loX+1,spacing=90.0
 var seeds=[Pt]();seeds.reserveCapacity(cols*(hiY-loY+1))
 for gy in loY...hiY {for gx in loX...hiX {
  let id=(gy+20)*91+gx+30,q=random(id,87)*tau
  seeds.append(((Double(gx)+0.5+0.20*sin(phase*2+q)+0.10*sin(phase*3+q*1.7))*spacing,(Double(gy)+0.5+0.18*cos(phase*3+q)+0.07*sin(phase*2+q*1.4))*spacing))
 }}
 for s in floorSamples {
  var u=s.u+45*sin(phase)+12*sin(phase*3+s.v*0.017)
  var v=s.v+40*cos(phase)+10*cos(phase*2+s.u*0.019)
  u += 18*sin(v*0.025+phase*2)+9*cos(v*0.045-phase*3)
  v += 12*sin(u*0.021-phase*3)
  let gx=Int(floor(u/spacing)),gy=Int(floor(v/spacing))
  var first=Double.infinity,second=Double.infinity
  for yy in (gy-1)...(gy+1) {for xx in (gx-1)...(gx+1) {
   guard xx>=loX,xx<=hiX,yy>=loY,yy<=hiY else{continue}
   let seed=seeds[(yy-loY)*cols+xx-loX],d=pow(u-seed.0,2)+pow(v-seed.1,2)
   if d<first {second=first;first=d}else if d<second {second=d}
  }}
  let gap=sqrt(second)-sqrt(first)
  let ridge=exp(-pow(gap/3.4,2)),halo=exp(-pow(gap/10,2))
  let shimmer=0.57+0.23*sin(phase*7+u*0.019)+0.18*cos(phase*5-v*0.014)
  let a=(0.65*ridge+0.17*halo)*shimmer*0.58*s.weight,i=s.pixel*4
  for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1-a)+[72.0,167.0,209.0][c]*a)))}
 }
}
func filtrationPump(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 // Enclosed housing and protective grille stay stationary. Only water and instruments move.
 for j in 0..<17 {
  let u=(t/5+Double(j)*0.381966).truncatingRemainder(dividingBy:1)
  dot(&p,722+3.5*sin(Double(j)*5+u*4),1383-u*51,0.7+Double(j%3)*0.35,[95,195,219],smooth(u*12)*smooth((1-u)*12)*0.65)
 }
 dot(&p,676,1412,2,[40,175,88],0.10+0.04*sin(phase*3))
 for (cx,cy,o) in [(506.0,812.0,0.2),(724.0,747.0,1.8)] {
  dot(&p,cx,cy,8,[144,151,142],0.6)
  let a = -1.4+0.06*sin(phase*3+o)+0.02*sin(phase*7+o)
  line(&p,(cx,cy),(cx+6.8*cos(a),cy+6.8*sin(a)),0.8,[29,40,43],0.9)
 }
}
struct CoffeeState {let a:Int,b:Int,u:Double,restMug:Double}
func coffeeState(_ seconds:Double)->CoffeeState? {
 let t=seconds.truncatingRemainder(dividingBy:20)
 guard t>=5.3 && t<15.5 else{return nil}
 let steps:[(Double,Double,Int,Int)]=[(5.3,6.2,6,0),(6.2,7.2,0,1),(7.2,7.8,1,2),(7.8,8.8,2,3),(8.8,9.4,3,4),(9.4,11.4,4,4),(11.4,12.4,4,5),(12.4,13.3,5,2),(13.3,13.9,2,1),(13.9,14.7,1,0),(14.7,15.5,0,6)]
 for (start,end,a,b) in steps where t>=start && t<end {
  let u=smooth((t-start)/(end-start))
  let rest = a==0 && b==1 ? 1-u:a==1 && b==0 ? u:(a==6 || b==6 || a==0 && b==0) ? 1.0:0.0
  return .init(a:a,b:b,u:u,restMug:rest)
 }
 return nil
}
// The cup is taken from the same pose sheet, so its resting and held positions match.
func restMug(_ p:inout [UInt8],_ opacity:Double) {
 guard opacity>0.001 else{return}
 let mug=coffeeTextures[1]
 for yy in 157..<190 {for xx in 213..<247 {
  // Exclude fingers at the left of the handle.
  if xx<222 && (yy<164 || yy>183){continue}
  let a=tex(mug,Double(xx),Double(yy),3)*opacity
  if a<0.04 {continue}
  let rgb=(0..<3).map{tex(mug,Double(xx),Double(yy),$0)*255/max(0.001,tex(mug,Double(xx),Double(yy),3))}
  let x=80+(Double(xx)-75)*0.88,y=1531+(Double(yy)-214)*0.88
  blend(&p,Int(x*sx),Int(y*sy),rgb,a)
 }}
}
func keeperV6(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 if let s=coffeeState(t) {
  currentStroke=0
  restMug(&p,s.restMug)
  drawPose(&p,"coffee",s.a,s.b,s.u,(80,1531),0.88,(75,214))
  line(&p,(186,1492),(206,1489),0.65,[43,37,28],0.85)
 }else{
  restMug(&p,1)
  let s=keeperState(t);currentStroke=s.writing ? stroke(t):0
  drawPose(&p,"keeper",s.a,s.b,s.mix,(80,1531),0.88,(75,214),1,0.0012*sin(phase*9))
  if t>=20.6 && t<24.8 {line(&p,(208,1492),(222,1487),0.7,[44,39,31],0.85)}
 }
}
struct ShoalMember {
 let group:Int,id:Int,offset:Pt,phase:Double,size:Double,fog:Double
}
let shoalMembers:[ShoalMember] = (0..<3).flatMap {g in
 (0..<[164,128,96][g]).map {j in
  let id=g*300+j+1000
  let gx=sqrt(-2*log(max(0.001,random(id,21))))*cos(tau*random(id,22))
  let gy=sqrt(-2*log(max(0.001,random(id,23))))*sin(tau*random(id,24))
  let ox=max(-1.9,min(1.9,gx))*[151.0,140.0,125.0][g]
  let oy=max(-1.85,min(1.85,gy))*[43.0,36.0,32.0][g]
  return .init(group:g,id:id,offset:(ox,oy),phase:random(id,25)*tau,size:0.090+random(id,26)*0.059,fog:0.14+random(id,27)*0.24+Double(g)*0.045)
 }
}
func shoalPoint(_ s:ShoalMember,_ t:Double)->Pt {
 let g=s.group,phase=tau*t/40,dir=g==1 ? -1.0:1.0
 let offset=[0.47,0.34,0.83][g]
 let u=(t/40+offset).truncatingRemainder(dividingBy:1),progress=driftProgress(u,g+720)
 let cx=dir>0 ? -650+2200*progress:1549-2200*progress
 // A delayed bend moves through the shoal; the entire school never turns in lockstep.
 let delayedPhase=phase-s.offset.0/310+Double(g)*1.9
 let tightness=0.92+0.19*sin(phase*2+Double(g)*2.1)
 let ox=s.offset.0*tightness+9*sin(phase*Double(3+s.id%3)+s.phase)
 let cy=[378.0,503.0,616.0][g]+35*sin(delayedPhase*2)+17*sin(delayedPhase*3+0.8)
 let separation=s.offset.1*(1+0.18*sin(phase*2+s.phase))
 let individual=4*sin(phase*Double(4+s.id%3)+s.phase)+2*sin(phase*Double(9+s.id%5)+s.phase*2)
 return (cx+ox,cy+separation+individual)
}
func drawShoals(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 for s in shoalMembers {
  let pos=shoalPoint(s,t)
  if pos.0 < -35 || pos.0>934 {continue}
  let before=shoalPoint(s,t-0.04),after=shoalPoint(s,t+0.04)
  let vx=after.0-before.0,vy=after.1-before.1,dir=s.group==1 ? -1.0:1.0
  // Small heading changes, independent tail beats and blue-silver reflections.
  let angle=max(-0.35,min(0.35,atan2(vy*dir,max(0.3,abs(vx)))))
  let tail=(sin(phase*Double(37+s.id%17)+s.phase)+1)/2
  let shimmer=0.04*sin(phase*Double(5+s.id%5)+s.phase)
  drawPose(&p,"ocean",4,4,tail,pos,s.size,(112,112),dir,angle,1,s.fog+shimmer)
 }
}
func varietyFishPoint(_ j:Int,_ t:Double)->Pt {
 let id=j+3000,phase=tau*t/40,q=random(id,30)*tau
 let species=[2,3,5,6,7,4][j%6]
 if species==3 {
  let u=(t/40+random(id,31)).truncatingRemainder(dividingBy:1),v=driftProgress(u,id)
  return (j%2==0 ? -90+1080*v:989-1080*v,310+random(id,32)*180+24*sin(phase*2+q))
 }
 if species==5 {
  return(170+155*sin(phase+q)+22*sin(phase*3+q),650+random(id,32)*125+17*sin(phase*2+q))
 }
 let x=450+(208+random(id,31)*107)*sin(phase+q)+25*sin(phase*3+q*1.7)
 let y=330+random(id,32)*300+29*sin(phase*2+q)+13*cos(phase*3+q*1.4)
 return(x,y)
}
func drawLoneFish(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 for j in 0..<42 {
  let pos=varietyFishPoint(j,t),before=varietyFishPoint(j,t-0.05),after=varietyFishPoint(j,t+0.05)
  let vx=after.0-before.0,vy=after.1-before.1,dir=vx>=0 ? 1.0:-1.0
  if pos.0 < -70 || pos.0>969 {continue}
  let angle=max(-0.36,min(0.36,atan2(vy*dir,abs(vx))))
  let idx=[2,3,5,6,7,4][j%6],tail=(sin(phase*Double(29+j%13)+Double(j)*1.8)+1)/2
  let size=idx==4 ? 0.13+random(j,33)*0.045:0.17+random(j,33)*0.095
  drawPose(&p,"ocean",idx,idx,tail,pos,size,(112,112),dir,angle,1,0.13+random(j,34)*0.20)
 }
}
var currentRayWing=0.0,currentRayPhase=0.0
struct RayState {let point:Pt,a:Int,b:Int,u:Double}
func rayState(_ seconds:Double)->RayState {
 let t=seconds.truncatingRemainder(dividingBy:40)
 if t>=7 && t<13 {
  let u=(t-7)/6,p=u*11,a=min(10,Int(p))
  return .init(point:(590+42.3*sin(Double.pi*u),430+80*smooth(u)),a:a,b:a+1,u:p-Double(a))
 }
 if t>=27 && t<33 {
  let u=(t-27)/6,p=(1-u)*11,a=min(10,Int(p))
  return .init(point:(280-42.3*sin(Double.pi*u),500-80*smooth(u)),a:a,b:a+1,u:p-Double(a))
 }
 if t>=13 && t<27 {
  let u=(t-13)/14
  return .init(point:(590-310*u,510-10*smooth(u)),a:11,b:11,u:0)
 }
 let u=(t>=33 ? t-33:t+7)/14
 return .init(point:(280+310*u,420+10*smooth(u)),a:0,b:0,u:0)
}
func drawRay(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 let s=rayState(t)
 currentRayPhase=phase*6
 currentRayWing=8.5*sin(currentRayPhase)+2.0*sin(phase*12+0.6)
 // Pose yaw is baked into twelve distinct drawings. Never rotate, mirror or squeeze the ray.
 let yaw=(Double(s.a)+(Double(s.b)-Double(s.a))*s.u)/11
 let key=max(0,min(120,Int((yaw*120).rounded())))
 drawPose(&p,"raymotion",key,key,0,s.point,2.08,(128,128),1,0,1)
}
// New rank-five foreground. The approved writing-only animation is reused unchanged.
struct LocalImage {let p:[UInt8],width:Int,height:Int}
func localImage(_ im:CGImage,_ width:Int,_ height:Int)->LocalImage {
 var p=[UInt8](repeating:0,count:width*height*4)
 p.withUnsafeMutableBytes {b in let ctx=CGContext(data:b.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:cs,bitmapInfo:bi)!;ctx.interpolationQuality = .high;ctx.draw(im,in:CGRect(x:0,y:0,width:width,height:height))}
 return .init(p:p,width:width,height:height)
}
func localSample(_ im:LocalImage,_ x:Double,_ y:Double,_ c:Int)->Double {
 guard x>=0,y>=0,x<Double(im.width-1),y<Double(im.height-1) else{return 0}
 let xx=Int(x),yy=Int(y),fx=x-Double(xx),fy=y-Double(yy),i=(yy*im.width+xx)*4+c
 return Double(im.p[i])*(1-fx)*(1-fy)+Double(im.p[i+4])*fx*(1-fy)+Double(im.p[i+im.width*4])*(1-fx)*fy+Double(im.p[i+im.width*4+4])*fx*fy
}
let writingSource=CGImageSourceCreateWithURL(folder.deletingLastPathComponent().appendingPathComponent("rank-1-writing-v1/writing-only-closeup-v1.gif") as CFURL,nil)!
let writingFrames:[LocalImage]=(0..<160).map{localImage(CGImageSourceCreateImageAtIndex(writingSource,$0,nil)!,264,300)}
let foregroundNativePolys:[[Pt]]=[
 // Background boxes, preserving the natural outline instead of a rectangular vignette.
 [(0,62),(180,45),(279,145),(282,430),(306,473),(250,610),(0,660)],
 // Head, connected body, both arms, legs, chair and feet.
 [(244,202),(300,202),(363,225),(412,266),(439,307),(441,345),(418,390),(384,425),(354,428),(360,483),(367,555),(382,611),(411,637),(456,626),(470,594),(487,576),(515,575),(527,596),(526,624),(498,644),(472,657),(429,695),(408,722),(357,747),(348,777),(418,779),(478,797),(499,829),(499,946),(513,1020),(543,1112),(531,1150),(496,1179),(447,1180),(404,1156),(382,1104),(356,1066),(318,1040),(280,1030),(254,1010),(238,982),(204,953),(176,900),(147,843),(132,782),(85,773),(55,745),(34,725),(0,725),(0,631),(109,627),(128,584),(143,509),(168,461),(200,417),(230,390),(213,353),(206,300),(219,246)],
 // Far hand resting on the left notebook page.
 [(351,546),(382,530),(418,530),(444,539),(449,552),(441,571),(407,579),(373,577)],
 // Notebook and tabletop only. Retain the original cabinet and its real cast shadow.
 [(0,548),(245,510),(374,516),(475,520),(615,539),(752,539),(881,568),(1070,601),(1140,639),(1144,681),(1040,715),(920,745),(540,742),(139,741),(0,679)],
 // Metal stationery cabinet.
 [(746,354),(791,335),(868,307),(951,311),(951,337),(1048,369),(1052,550),(1023,600),(747,561)],
 // Desk lamp and stand.
 [(448,257),(468,207),(500,181),(545,170),(550,135),(573,132),(581,171),(618,184),(648,218),(658,251),(681,260),(711,293),(723,329),(723,498),(670,513),(632,522),(508,520),(496,498),(527,478),(548,472),(551,333),(533,313),(525,282)],
 // Pen holder and pencils.
 [(611,418),(637,383),(648,352),(663,354),(675,389),(690,354),(701,355),(710,387),(721,353),(734,360),(721,411),(708,430),(705,541),(614,540)],
 // The existing foreground crate.
 [(0,1082),(457,1208),(457,1337),(0,1337)]
]
let foregroundPolys:[[Pt]]=foregroundNativePolys.map{poly in poly.map{point in (point.0*264.0/1176.0,point.1*300.0/1337.0)}}
let foregroundMask:[Double]=(0..<264*300).map{k in
 let x=Double(k%264),y=Double(k/264)
 if foregroundPolys.contains(where:{polygon(x,y,$0)}) {return 1}
 var d=Double.infinity
 for poly in foregroundPolys {for j in poly.indices {d=min(d,capsuleDistance(x,y,poly[j],poly[(j+1)%poly.count]))}}
 return smooth(1-d/1.4)
}
func keeperWritingOnly(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 let index=Int((t*20).rounded())%160,im=writingFrames[index]
 for y in 0..<300 {for x in 0..<264 {
  let k=y*264+x,a=foregroundMask[k]
  if a>0.001 {let i=k*4;blend(&p,x,y+820,(0..<3).map{Double(im.p[i+$0])},a)}
 }}
}
// A soft stationary contact shadow follows the original cabinet edge onto the floor.
func deskContactShadow(_ p:inout [UInt8]) {
 for y in 988..<1120 {
  let edge=253.0-0.085*Double(y-982)
  let vertical=smooth(Double(y-988)/19)*smooth(Double(1120-y)/14)
  for x in max(0,Int(edge))..<min(w,Int(edge)+42) {
   let distance=Double(x)-edge
   if distance<0 {continue}
   let falloff=smooth(distance/3.5)*(0.12*exp(-distance/11)+0.045*exp(-distance/23))*vertical
   let i=(y*w+x)*4
   for c in 0..<3 {p[i+c]=UInt8(Double(p[i+c])*(1-falloff))}
  }
 }
}
func pixelDot(_ p:inout [UInt8],_ x:Double,_ y:Double,_ radius:Double,_ rgb:[Double],_ alpha:Double) {
 dot(&p,x/sx,y/sy,radius/sx,rgb,alpha)
}
func pixelLine(_ p:inout [UInt8],_ a:Pt,_ b:Pt,_ radius:Double,_ rgb:[Double],_ alpha:Double) {
 line(&p,(a.0/sx,a.1/sy),(b.0/sx,b.1/sy),radius/sx,rgb,alpha)
}
let bottle:LocalImage = {
 let src=CGImageSourceCreateWithURL(outputFolder.deletingLastPathComponent().appendingPathComponent("rank-5-v7/sample-bottle.png") as CFURL,nil)!,im=CGImageSourceCreateImageAtIndex(src,0,nil)!,rgba=localImage(im,im.width,im.height)
 var minX=im.width,minY=im.height,maxX=0,maxY=0
 for y in 0..<im.height {for x in 0..<im.width where rgba.p[(y*im.width+x)*4+3]>35 {minX=min(minX,x);minY=min(minY,y);maxX=max(maxX,x);maxY=max(maxY,y)}}
 let crop=im.cropping(to:CGRect(x:minX,y:minY,width:maxX-minX+1,height:maxY-minY+1))!
 return localImage(crop,22,32)
}()
func deskLife(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 // Volumetric continuous wisps, drifting upward; no isolated steam dots.
 for y in 914..<949 {for x in 126..<153 {
  let rise=949-Double(y),envelope=smooth(rise/3)*smooth((35-rise)/9)
  var density=0.0
  for j in 0..<3 {
   let q=Double(j),center=139+(1.2+rise*0.10)*sin(rise*0.26-phase*8+q*1.9)+1.1*sin(phase*3+q)
   let width=0.8+rise*0.036,dx=(Double(x)-center)/width
   density += exp(-dx*dx*0.9)*(0.53+0.47*sin(rise*0.28-phase*9+q*2.1))*envelope*0.14
  }
  blend(&p,x,y,[194,202,201],min(0.46,density))
 }}
 // A fixed glass water-sample bottle on the clear front portion of the wooden desk.
 for y in 0..<bottle.height {for x in 0..<bottle.width {
  let i=(y*bottle.width+x)*4,a=Double(bottle.p[i+3])/255
  if a>0.005 {blend(&p,163+x,934+y,(0..<3).map{Double(bottle.p[i+$0])/a},a)}
 }}
 for j in 0..<7 {
  let q=Double(j),u=(t/4+q*0.381966).truncatingRemainder(dividingBy:1)
  let x=170+Double(j%3)*2+0.7*sin(u*5+q),y=961-u*8.4
  pixelDot(&p,x,y,j%3==0 ? 0.72:0.45,[162,231,235],smooth(u*8)*smooth((1-u)*8)*0.88)
 }
 // Two very fine loose hair tips, without changing skull, face, clothing or torso.
 for strand in 0..<2 {
  let q=Double(strand),root:Pt=(92.5-q*1.8,899.8+q*1.9)
  var previous=root
  for j in 1...20 {
   let u=Double(j)/20,wind=(1.25*sin(phase*11+q*1.7)+0.55*sin(phase*17+q))*pow(u,1.7)
   let pt:Pt=(root.0-1.3*u+wind,root.1+12.5*u)
   pixelLine(&p,previous,pt,0.52,[24,25,39],0.90)
   if strand==0 {pixelLine(&p,(previous.0+0.65,previous.1),(pt.0+0.65,pt.1),0.28,[96,66,58],0.50)}
   previous=pt
  }
 }
 // A gentle shared fluctuation of the lamp core and the reflected pool on the desk.
 let flicker=0.13*sin(phase*11+0.7)+0.055*sin(phase*23+1.9)+0.024*sin(phase*61+2.3)-0.045*pow(max(0,sin(phase*37+1.1)),12)
 for y in 854..<982 {for x in 85..<206 {
  let lamp=exp(-pow((Double(x)-125.5)/20,2)-pow((Double(y)-884)/22,2))
  let pool=exp(-pow((Double(x)-139)/59,2)-pow((Double(y)-956)/18,2))*0.27
  let a=flicker*(lamp+pool),i=(y*w+x)*4
  for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1+a))))}
 }}
}
let penguinCell:LocalImage = {
 let src=CGImageSourceCreateWithURL(outputFolder.deletingLastPathComponent().appendingPathComponent("rank-5-v7/penguin-flap-atlas.png") as CFURL,nil)!,im=CGImageSourceCreateImageAtIndex(src,0,nil)!
 let cw=im.width/4,ch=im.height/2,crop=im.cropping(to:CGRect(x:cw*2,y:0,width:cw,height:ch))!
 return localImage(crop,440,440)
}()
func penguinPart(_ poly:[Pt])->LocalImage {
 var pixels=penguinCell.p
 for y in 0..<440 {for x in 0..<440 where !polygon(Double(x),Double(y),poly) {let i=(y*440+x)*4;for c in 0..<4 {pixels[i+c]=0}}}
 return .init(p:pixels,width:440,height:440)
}
let penguinCore=penguinPart([(147,50),(202,44),(252,49),(284,76),(298,117),(290,158),(296,181),(306,211),(317,252),(323,304),(321,347),(310,374),(316,391),(295,403),(258,403),(239,394),(214,401),(184,400),(154,393),(157,382),(174,370),(166,344),(158,315),(153,281),(156,248),(161,220),(168,194),(173,171),(173,142),(168,119),(158,100),(149,85)])
let penguinLeft=penguinPart([(188,205),(166,196),(126,191),(80,193),(44,201),(33,215),(41,232),(80,244),(130,250),(173,242),(192,230)])
let penguinRight=penguinPart([(283,199),(321,194),(359,199),(394,210),(417,221),(424,236),(408,248),(376,250),(344,247),(298,240),(280,226)])
// Feet are pinned; a connected deformation lets the torso carry the flipper impulse.
var bodySway=0.0,bodyBob=0.0,headNod=0.0,bodyBreath=0.0
func penguinBodyOffset(_ x:Double,_ y:Double)->Pt {
 let height=1090-y,weight=smooth(height/69),neck=smooth((height-45)/26)
 let dx=bodySway*weight+headNod*(y-1041)*neck
 let dy=bodyBob*weight+bodyBreath*exp(-pow((height-39)/21,2))*smooth(height/16)+headNod*(x-273)*neck
 return(dx,dy)
}
func stampPenguin(_ p:inout [UInt8],_ im:LocalImage,_ pivot:Pt,_ destination:Pt,_ angle:Double,_ tipBend:Double=0,_ bodyMotion:Bool=false) {
 let z=0.218,co=cos(angle),si=sin(angle)
 for y in 992..<1098 {for x in 229..<329 {
  var px=Double(x),py=Double(y)
  if bodyMotion {for _ in 0..<3 {let d=penguinBodyOffset(px,py);px=Double(x)-d.0;py=Double(y)-d.1}}
  let dx=(px-destination.0)/z,dy=(py-destination.1)/z
  let u=co*dx+si*dy+pivot.0
  var v = -si*dx+co*dy+pivot.1
  v -= tipBend*pow(min(1,abs(u-pivot.0)/130),1.5)
  let a=localSample(im,u,v,3)/255
  if a>0.01 {blend(&p,x,y,(0..<3).map{localSample(im,u,v,$0)/a},a)}
 }}
}
func penguin(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 let feet:Pt=(278,1090),z=0.218
 for y in 1084..<1097 {for x in 253..<304 {
  let d=pow((Double(x)-278)/22,2)+pow((Double(y)-1090)/4.1,2)
  if d<3 {blend(&p,x,y,[8,15,24],exp(-d*1.4)*0.38)}
 }}
 let cycle=(t/(40/6)).truncatingRemainder(dividingBy:1),active=smooth(cycle/0.035)*smooth((0.64-cycle)/0.07)
 let beat=cycle*tau*5
 let flap=(-0.82+1.42*(0.5-0.5*cos(beat)))*active-0.82*(1-active)
 bodySway=1.4*sin(beat-0.6)*active+0.32*sin(phase*4)
 bodyBob=(-0.4-1.35*sin(beat-0.2))*active+0.32*sin(phase*6)
 headNod=0.032*sin(beat-0.9)*active+0.009*sin(phase*3)
 bodyBreath=0.32*sin(phase*12)
 let leftPivot:Pt=(179,218),rightPivot:Pt=(291,219)
 let leftBase:Pt=(feet.0+(leftPivot.0-234)*z,feet.1+(leftPivot.1-397)*z)
 let rightBase:Pt=(feet.0+(rightPivot.0-234)*z,feet.1+(rightPivot.1-397)*z)
 let dl=penguinBodyOffset(leftBase.0,leftBase.1),dr=penguinBodyOffset(rightBase.0,rightBase.1)
 let left:Pt=(leftBase.0+dl.0,leftBase.1+dl.1)
 let right:Pt=(rightBase.0+dr.0,rightBase.1+dr.1)
 stampPenguin(&p,penguinLeft,leftPivot,left,flap,3*sin(phase*30))
 stampPenguin(&p,penguinRight,rightPivot,right,-flap,3*sin(phase*30+0.4))
 stampPenguin(&p,penguinCore,(234,397),feet,0,0,true)
}

func frame(_ f:Int)->[UInt8] {
 let t=Double(f%n)/Double(fps),phase=tau*t/40
 var p=base
 for y in Int(160*sy)...Int(245*sy) {for x in 0..<w {
  let px=Double(x)/sx,py=Double(y)/sy
  if !rearMask[y*w+x] {continue}
  let edge=smooth((py-160)/15)*smooth((245-py)/20)
  blend(&p,x,y,(0..<3).map{sample(plate,px+edge*2*sin(py*0.06+phase*5),py+edge*0.7*sin(px*0.04-phase*3),$0)},edge)
 }}
 quietReflection(&p,phase)
 drawShoals(&p,t,phase)
 drawLoneFish(&p,t,phase)
 drawRay(&p,t,phase)
 for j in 0..<15 {
  let r=route(j+300,t,true)
  drawPose(&p,"fish",j%8,j%8,(sin(r.tail*tau)+1)/2,r.point,r.size,(112,112),r.direction,0,2,0.06)
 }
 let jellyPositions:[(Double,Double,Double)]=[(661,950,0.46),(707,938,0.44),(749,949,0.50),(797,939,0.43),(868,945,0.48),(681,964,0.68),(724,974,0.64),(770,960,0.62),(808,979,0.66),(847,961,0.70),(883,978,0.59),(659,991,0.68),(700,980,0.87),(749,991,0.85),(806,982,0.90),(861,989,0.86)]
 for j in jellyPositions.indices {
  let s=jellies[j%jellies.count],q=Double(j),spec=jellyPositions[j]
  let pulse=sin(phase*Double(5+j%6)+q*1.73)
  draw(&p,s,(spec.0+3*sin(phase*Double(j%2+1)+q*2.4),spec.1+3.5*sin(phase*Double(j%3+1)+q*1.9)),spec.2*(1+0.045*pulse),0,1,2.5*sin(phase*Double(5+j%6)+q*1.73+0.7),3)
 }
 bubbles(&p,t)
 filtrationPump(&p,t,phase)
 keeperWritingOnly(&p,t,phase)
 deskContactShadow(&p)
 deskLife(&p,t,phase)
 penguin(&p,t,phase)
 naturalLamps(&p,phase)
 return p
}

func naturalLamps(_ p:inout [UInt8],_ phase:Double) {
 let lamps:[(Double,Double,Double,Double)]=[(181,98,32,0.3),(650,147,27,1.7),(124,918,38,3.2),(821,871,32,4.6),(195,1381,43,5.5)]
 for (cx,cy,r,offset) in lamps {
  let fluct=0.08*sin(phase*Double(Int(offset)+7)+offset)+0.035*sin(phase*23+offset*2.7)+0.013*sin(phase*61+offset)-0.08*pow(max(0,sin(phase*37+offset)),12)
  for y in max(0,Int((cy-r*1.6)*sy))...min(h-1,Int((cy+r*1.6)*sy)) {for x in max(0,Int((cx-r*1.6)*sx))...min(w-1,Int((cx+r*1.6)*sx)) {
   let d=pow((Double(x)/sx-cx)/r,2)+pow((Double(y)/sy-cy)/r,2),weight=exp(-d*2),i=(y*w+x)*4
   for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1+fluct*weight))))}
  }}
 }
}

// Stable global palette + transparent delta frames avoids flickering static artwork.
struct Bin {let r:Int,g:Int,b:Int,count:Int}
var histogram:[Int:Int]=[:]
for y in stride(from:0,to:h,by:2) {for x in stride(from:0,to:w,by:2) {
 let i=(y*w+x)*4,key=(Int(base[i])>>3)<<10 | (Int(base[i+1])>>3)<<5 | Int(base[i+2])>>3
 histogram[key,default:0]+=1
}}
// Include colorful new sprite colors in the global palette, not just the blue background.
for sprite in fishTextures+keeperTextures+Array(oceanTextures[2...7])+coffeeTextures+turnTextures {
 for k in stride(from:0,to:sprite.width*sprite.height,by:7) {
  let i=k*4,a=Double(sprite.p[i+3])/255
  if a<0.8 {continue}
  let r=Int(Double(sprite.p[i])/a),g=Int(Double(sprite.p[i+1])/a),b=Int(Double(sprite.p[i+2])/a)
  let key=(min(255,r)>>3)<<10 | (min(255,g)>>3)<<5 | min(255,b)>>3
  histogram[key,default:0]+=2
 }
}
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
let previewFrames=[0,13,27,40,80,135,200,300,400,540,660,790]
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
 let p=frame((f+80)%n);var indices=[UInt8]();indices.reserveCapacity(w*h)
 for k in 0..<w*h {let i=k*4,v=index(p[i],p[i+1],p[i+2]);indices.append(f>0 && previous[k]==v ? 0:v);previous[k]=v}
 gif.append(contentsOf:[0x21,0xF9,4,UInt8(f==0 ? 4:5),5,0,0,0,0x2C]);word(0);word(0);word(w);word(h);byte(0);byte(8)
 let bytes=lzw(indices)
 for a in stride(from:0,to:bytes.count,by:255){let b=min(a+255,bytes.count);byte(b-a);gif.append(contentsOf:bytes[a..<b])};byte(0)
 if previewFrames.contains(f) {png(p,"preview-\(f).png")}
 if f%50==0 {print("Rendered \(f)/\(n)");fflush(stdout)}
}
byte(0x3B)
let out=outputFolder.appendingPathComponent("rank-5-aquarium-v8.gif")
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
for (label,r) in [("writing",CGRect(x:150,y:1440,width:55,height:90)),("penguin",CGRect(x:368,y:1565,width:135,height:142)),("steam",CGRect(x:196,y:1420,width:45,height:63)),("sampleBottle",CGRect(x:258,y:1480,width:30,height:32)),("pump",CGRect(x:706,y:1330,width:32,height:57)),("smallTank",CGRect(x:8,y:990,width:260,height:145)),("jellyfish",CGRect(x:645,y:918,width:250,height:100)),("mainTank",CGRect(x:70,y:270,width:570,height:320)),("floorCaustics",CGRect(x:390,y:1220,width:100,height:270))] {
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
let report:[String:Any]=["rayTurnDrawings":12,"rayTurnsPerLoop":2,"rearFishSpecies":6,"shoalFish":shoalMembers.count,"independentFish":42,"coffeeDrinking":false,"approvedWritingFramesReused":160,"penguinFootPosition":[278,1090],"penguinFlapping":true,"penguinBodyFollowsFlaps":true,"originalDeskCabinetAndShadowRetained":true,"deskSteam":true,"lampFlicker":true,"looseHair":true,"sampleBottleBubbles":true,"frames":n,"durationSeconds":seconds,"bytes":gif.count,"changedPixelsByRegion":regions,"loopSeamMeanDifference":seam,"normalFrameMeanDifference":step]
try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:outputFolder.appendingPathComponent("verification.json"))
print("Verified complete rank-five master: \(n) frames, \(seconds) sec, \(gif.count) bytes")
