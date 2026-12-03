import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Registered layers, not full-frame image warps. Coordinates use the 899 x 1750 concept.
let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v6")
let outputFolder=folder.deletingLastPathComponent().appendingPathComponent("rank-1-v3")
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

struct Texture {let pixels:[UInt8],width:Int,height:Int}
func cgPixels(_ im:CGImage)->Texture {
 let width=im.width,height=im.height
 var p=[UInt8](repeating:0,count:width*height*4)
 p.withUnsafeMutableBytes {b in
  let ctx=CGContext(data:b.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,space:cs,bitmapInfo:bi)!
  ctx.draw(im,in:CGRect(x:0,y:0,width:width,height:height))
 }
 for k in 0..<width*height {
  let i=k*4,a=Int(p[i+3])
  if a<24 {for c in 0..<4 {p[i+c]=0}}
  else if a>220 {for c in 0..<3 {p[i+c]=UInt8(min(255,Int(p[i+c])*255/a))};p[i+3]=255}
 }
 return .init(pixels:p,width:width,height:height)
}
func trimmed(_ t:Texture)->Texture {
 var left=t.width,top=t.height,right=0,bottom=0
 for y in 0..<t.height {for x in 0..<t.width where t.pixels[(y*t.width+x)*4+3]>28 {
  left=min(left,x);right=max(right,x);top=min(top,y);bottom=max(bottom,y)
 }}
 left=max(0,left-2);top=max(0,top-2);right=min(t.width-1,right+2);bottom=min(t.height-1,bottom+2)
 let width=right-left+1,height=bottom-top+1
 var p=[UInt8](repeating:0,count:width*height*4)
 for y in 0..<height {for x in 0..<width {for c in 0..<4 {p[(y*width+x)*4+c]=t.pixels[((y+top)*t.width+x+left)*4+c]}}}
 return .init(pixels:p,width:width,height:height)
}
let atlasSource=CGImageSourceCreateWithURL(outputFolder.appendingPathComponent("keeper-rig-cutout.png") as CFURL,nil)!
let atlas=CGImageSourceCreateImageAtIndex(atlasSource,0,nil)!
let cells:[Texture]=(0..<8).map {j in
 let rect=CGRect(x:Double(j%4)*Double(atlas.width)/4,y:Double(j/4)*Double(atlas.height)/2,width:Double(atlas.width)/4,height:Double(atlas.height)/2)
 return cgPixels(atlas.cropping(to:rect)!)
}
let parts=cells.map(trimmed)
// Reuse the approved writing pose for the fixed head and jacket, preserving her identity.
let fixedTorso:Texture = {
 let url=folder.deletingLastPathComponent().appendingPathComponent("rank-5-v2/keeper-0.rgba")
 var p=Array(try! Data(contentsOf:url))
 let width=224,height=224
 for y in 0..<height {for x in 0..<width {
  let boundary:Double
  if y<100 {boundary=224}
  else if y<125 {boundary=135-Double(y-100)*0.45}
  else if y<175 {boundary=124-Double(y-125)*0.10}
  else if y<190 {boundary=119+Double(y-175)/3}
  else {boundary=124+Double(y-190)*22/15}
  let a=1-smooth((Double(x)-boundary)/2)
  let i=(y*width+x)*4
  let oldAlpha=Int(p[i+3])
  if oldAlpha>220 {
   for c in 0..<3 {p[i+c]=UInt8(min(255,Int(p[i+c])*255/oldAlpha))}
   p[i+3]=255
  }
  for c in 0..<4 {p[i+c]=UInt8(Double(p[i+c])*a)}
 }}
 return .init(pixels:p,width:width,height:height)
}()
let leftPalm:Texture = {
 let t=cells[0],x0=326,y0=388,width=107,height=53
 var p=[UInt8](repeating:0,count:width*height*4)
 for y in 0..<height {for x in 0..<width {for c in 0..<4 {p[(y*width+x)*4+c]=t.pixels[((y+y0)*t.width+x+x0)*4+c]}}}
 return .init(pixels:p,width:width,height:height)
}()
func tex(_ t:Texture,_ x:Double,_ y:Double,_ c:Int)->Double {
 guard x>=0,y>=0,x<Double(t.width-1),y<Double(t.height-1) else{return 0}
 let ix=Int(x),iy=Int(y),fx=x-Double(ix),fy=y-Double(iy),i=(iy*t.width+ix)*4+c
 let p=t.pixels
 return (Double(p[i])*(1-fx)*(1-fy)+Double(p[i+4])*fx*(1-fy)+Double(p[i+t.width*4])*(1-fx)*fy+Double(p[i+t.width*4+4])*fx*fy)/255
}
func paint(_ p:inout [UInt8],_ t:Texture,_ position:Pt,_ size:Pt,_ anchor:Pt=(0.5,0.5),_ angle:Double=0,_ opacity:Double=1,_ region:Int=0) {
 let ca=cos(angle),sa=sin(angle),radius=hypot(size.0,size.1)+4
 let left=max(0,Int((position.0-radius)*sx)),right=min(w-1,Int((position.0+radius)*sx))
 let top=max(0,Int((position.1-radius)*sy)),bottom=min(h-1,Int((position.1+radius)*sy))
 guard left<=right,top<=bottom else{return}
 for y in top...bottom {for x in left...right {
  let dx=Double(x)/sx-position.0,dy=Double(y)/sy-position.1
  let xx=(dx*ca+dy*sa)/size.0*Double(t.width)+anchor.0*Double(t.width)
  var yy=(-dx*sa+dy*ca)/size.1*Double(t.height)+anchor.1*Double(t.height)
  if region==1 && yy>190 {yy=190+(yy-190)/1.8}
  let alpha=tex(t,xx,yy,3)*opacity
  if alpha<0.025 {continue}
  var gate=1.0
  if region==1 {gate=smooth((yy-95)/3)}
  else if region==2 {gate=1-smooth((yy-95)/3)}
  if gate<0.001 {continue}
  let rgb=(0..<3).map {tex(t,xx,yy,$0)*255/max(0.001,tex(t,xx,yy,3))}
  blend(&p,x,y,rgb,alpha*gate)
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
func interpolate(_ a:Pt,_ b:Pt,_ u:Double)->Pt {let v=smooth(u);return(a.0+(b.0-a.0)*v,a.1+(b.1-a.1)*v)}
func elbow(_ shoulder:Pt,_ wrist:Pt,_ l1:Double,_ l2:Double)->Pt {
 let dx=wrist.0-shoulder.0,dy=wrist.1-shoulder.1,d=max(abs(l1-l2)+0.2,min(l1+l2-0.2,hypot(dx,dy)))
 let ux=dx/max(0.001,hypot(dx,dy)),uy=dy/max(0.001,hypot(dx,dy))
 let along=(l1*l1-l2*l2+d*d)/(2*d),height=sqrt(max(0,l1*l1-along*along))
 return(shoulder.0+ux*along-uy*height,shoulder.1+uy*along+ux*height)
}
func arm(_ p:inout [UInt8],_ shoulder:Pt,_ wrist:Pt,_ l1:Double,_ l2:Double,_ far:Bool=false) {
 let e=elbow(shoulder,wrist,l1,l2)
 let upperAngle=atan2(e.1-shoulder.1,e.0-shoulder.0)-Double.pi/2
 paint(&p,parts[1],((shoulder.0+e.0)/2,(shoulder.1+e.1)/2),(far ? 18:22,l1+9),(0.5,0.5),upperAngle)
 let angle=atan2(wrist.1-e.1,wrist.0-e.0)
 paint(&p,parts[2],((e.0+wrist.0)/2,(e.1+wrist.1)/2),(l2+6,far ? 12:15),(0.5,0.5),angle)
}
let leftWrist:Pt=(137,1475),rightShoulder:Pt=(115,1440),writingWrist:Pt=(171,1486),penWrist:Pt=(175,1511)
let restCup:Pt=(220,1495),sipCup:Pt=(162,1422)
struct Action {let wrist:Pt,hand:Int,cup:Pt,cupAngle:Double,penOnDesk:Bool,page:Double?,writing:Bool}
func stroke(_ t:Double)->Double {
 let q=(t*0.67).truncatingRemainder(dividingBy:1)
 guard q<0.60 else{return 0}
 return sin(q*Double.pi/0.60)*(sin(q*20)+0.35*sin(q*39))
}
func action(_ seconds:Double)->Action {
 let t=seconds.truncatingRemainder(dividingBy:20)
 func result(_ w:Pt,_ hand:Int,_ cup:Pt=restCup,_ angle:Double=0,_ pen:Bool=true,_ page:Double?=nil,_ writing:Bool=false)->Action {
  .init(wrist:w,hand:hand,cup:cup,cupAngle:angle,penOnDesk:pen,page:page,writing:writing)
 }
 if seconds>=18 && seconds<24.9 {
  let q=seconds
  if q<18.8 {return result(interpolate(writingWrist,penWrist,(q-18)/0.8),3,restCup,0,false)}
  if q<19.5 {return result(interpolate(penWrist,(185.44,1484.8),(q-18.8)/0.7),5)}
  if q<20.2 {return result((185.44,1484.8),7)}
  if q<22.8 {
   let u=smooth((q-20.2)/2.6),v=0.88
   let x=169+cos(Double.pi*u)*38*v-17
   let y=1476+cos(Double.pi*u)*10*v-sin(Double.pi*u)*25*v
   return result((x,y),7,restCup,0,true,u)
  }
  if q<23.5 {return result(interpolate((118.56,1467.2),penWrist,(q-22.8)/0.7),5,restCup,0,true,1)}
  if q<24 {return result(penWrist,3,restCup,0,false)}
  return result(interpolate(penWrist,writingWrist,(q-24)/0.9),3,restCup,0,false)
 }
 if t>=5.3 && t<15.7 {
  if t<6.1 {return result(interpolate(writingWrist,penWrist,(t-5.3)/0.8),3,restCup,0,false)}
  if t<7.4 {return result(interpolate(penWrist,(190,1494),(t-6.1)/1.3),5)}
  if t<7.9 {return result((190,1494),4)}
  if t<9.2 {
   let cup=interpolate(restCup,sipCup,(t-7.9)/1.3)
   return result((cup.0-30,cup.1-1),4,cup)
  }
  if t<11 {return result((132,1421),4,sipCup,-0.15*sin(Double.pi*(t-9.2)/1.8))}
  if t<12.6 {
   let cup=interpolate(sipCup,restCup,(t-11)/1.6)
   return result((cup.0-30,cup.1-1),4,cup)
  }
  if t<13 {return result((190,1494),4)}
  if t<14.1 {return result(interpolate((190,1494),penWrist,(t-13)/1.1),5)}
  if t<14.9 {return result(penWrist,3,restCup,0,false)}
  return result(interpolate(penWrist,writingWrist,(t-14.9)/0.8),3,restCup,0,false)
 }
 let u=stroke(seconds)
 return result((writingWrist.0+u*1.2,writingWrist.1+u*0.65),3,restCup,0,false,nil,true)
}
func coffeeState(_ seconds:Double)->Bool? {
 let t=seconds.truncatingRemainder(dividingBy:20)
 return t>=5.3 && t<15.7 ? true:nil
}
func page(_ p:inout [UInt8],_ u:Double) {
 let top:Pt=(169,1476),hinge:Pt=(-11,25),original:Pt=(38,10)
 let d:Pt=(original.0*cos(Double.pi*u),original.1*cos(Double.pi*u)-25*sin(Double.pi*u))
 let determinant=hinge.0*d.1-hinge.1*d.0
 if abs(determinant)<1 {return}
 let vertices=[top,(top.0+hinge.0,top.1+hinge.1),(top.0+d.0,top.1+d.1),(top.0+hinge.0+d.0,top.1+hinge.1+d.1)]
 let minX=max(0,Int(vertices.map{$0.0}.min()!*sx)-1),maxX=min(w-1,Int(vertices.map{$0.0}.max()!*sx)+1)
 let minY=max(0,Int(vertices.map{$0.1}.min()!*sy)-1),maxY=min(h-1,Int(vertices.map{$0.1}.max()!*sy)+1)
 for y in minY...maxY {for x in minX...maxX {
  let dx=Double(x)/sx-top.0,dy=Double(y)/sy-top.1
  let a=(dx*d.1-dy*d.0)/determinant,b=(hinge.0*dy-hinge.1*dx)/determinant
  guard a>=0,a<=1,b>=0,b<=1 else{continue}
  let xx=top.0+a*hinge.0+b*original.0,yy=top.1+a*hinge.1+b*original.1
  let color=(0..<3).map{sample(plate,xx,yy,$0)*(1-0.12*sin(Double.pi*u))}
  blend(&p,x,y,color,0.96)
 }}
}
func keeperRig(_ p:inout [UInt8],_ t:Double,_ phase:Double) {
 let s=action(t)
 if let u=s.page {page(&p,u)}
 // Left arm and palm remain in exactly the same position in every action.
 arm(&p,(98,1443),leftWrist,43,38,true)
 arm(&p,rightShoulder,s.wrist,49,49)
 let bodySize:Pt=(Double(fixedTorso.width)*0.88,Double(fixedTorso.height)*0.88)
 paint(&p,fixedTorso,(14,1342.68),bodySize,(0,0),0,1,1)
 let look=t>=35.7 && t<39.5 ? -0.018*sin(Double.pi*(t-35.7)/3.8):0
 let neck:Pt=(14+117*0.88,1342.68+95*0.88)
 paint(&p,fixedTorso,neck,bodySize,(117/Double(fixedTorso.width),95/Double(fixedTorso.height)),look,1,2)
 // Mug is one unchanged raster; fingers overlap its handle.
 let mug=parts[6],mugHeight=30*Double(mug.height)/Double(mug.width)
 paint(&p,mug,s.cup,(30,mugHeight),(0.66,0.5),s.cupAngle)
 paint(&p,leftPalm,leftWrist,(24,24*53/107),(0,23.0/53))
 let hand=parts[s.hand],width=s.hand==3 ? 23.0:s.hand==7 ? 20.0:18.0
 let height=width*Double(hand.height)/Double(hand.width)
 let anchorY=s.hand==3 ? 0.78:0.68
 paint(&p,hand,s.wrist,(width,height),(0.04,anchorY),s.hand==3 ? 0.12:0)
 if s.penOnDesk {line(&p,(176,1522),(203,1518),0.65,[43,37,28],0.85)}
}
// The reveal remains in the full-world coordinates: no crop, zoom or camera change.
// An elliptical feather avoids a rectangular cutout around the desk.
let rankOneMask:[Double]=(0..<w*h).map {k in
 let x=Double(k%w)/sx,y=Double(k/w)/sy
 let radius=sqrt(pow((x-140)/300,2)+pow((y-1535)/270,2))
 return 1-smooth((radius-0.70)/0.30)
}
func concealUnrevealed(_ p:inout [UInt8]) {
 for k in 0..<w*h {
  let a=rankOneMask[k],i=k*4
  for c in 0..<3 {p[i+c]=UInt8(Double(p[i+c])*a)}
 }
}
let maskedBase:[UInt8] = {var p=base;concealUnrevealed(&p);return p}()
func frame(_ f:Int)->[UInt8] {
 let t=Double(f%n)/Double(fps),phase=tau*t/40
 var p=base
 keeperRig(&p,t,phase)
 naturalLamps(&p,phase)
 concealUnrevealed(&p)
 return p
}

func naturalLamps(_ p:inout [UInt8],_ phase:Double) {
 let lamps:[(Double,Double,Double,Double)]=[(195,1381,43,5.5)]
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
 let i=(y*w+x)*4,key=(Int(maskedBase[i])>>3)<<10 | (Int(maskedBase[i+1])>>3)<<5 | Int(maskedBase[i+2])>>3
 histogram[key,default:0]+=1
}}
// Include colorful new sprite colors in the global palette, not just the blue background.
for sprite in parts+[fixedTorso,leftPalm] {
 for k in stride(from:0,to:sprite.width*sprite.height,by:7) {
  let i=k*4,a=Double(sprite.pixels[i+3])/255
  if a<0.8 {continue}
  let r=Int(Double(sprite.pixels[i])/a),g=Int(Double(sprite.pixels[i+1])/a),b=Int(Double(sprite.pixels[i+2])/a)
  let key=(min(255,r)>>3)<<10 | (min(255,g)>>3)<<5 | min(255,b)>>3
  histogram[key,default:0]+=2
 }
}
var boxes=[histogram.map {key,count in Bin(r:((key>>10)&31)*8+4,g:((key>>5)&31)*8+4,b:(key&31)*8+4,count:count)}]
func spread(_ b:[Bin])->(Int,Int) {
 let ranges=[b.map(\.r).max()!-b.map(\.r).min()!,b.map(\.g).max()!-b.map(\.g).min()!,b.map(\.b).max()!-b.map(\.b).min()!]
 let axis=ranges.enumerated().max(by:{$0.element<$1.element})!.offset;return(axis,ranges[axis])
}
while boxes.count<254 {
 guard let idx=boxes.indices.filter({boxes[$0].count>1}).max(by:{Double(spread(boxes[$0]).1)*sqrt(Double(boxes[$0].reduce(0){$0+$1.count})) < Double(spread(boxes[$1]).1)*sqrt(Double(boxes[$1].reduce(0){$0+$1.count}))}) else{break}
 let axis=spread(boxes[idx]).0,ordered=boxes.remove(at:idx).sorted{a,b in (axis==0 ? a.r:axis==1 ? a.g:a.b)<(axis==0 ? b.r:axis==1 ? b.g:b.b)}
 let total=ordered.reduce(0){$0+$1.count};var sum=0,cut=1
 for j in 0..<(ordered.count-1) {sum+=ordered[j].count;cut=j+1;if sum>=total/2{break}}
 boxes.append(Array(ordered[..<cut]));boxes.append(Array(ordered[cut...]))
}
var palette:[[Int]]=[[0,0,0],[0,0,0]]+boxes.map{b in let total=b.reduce(0){$0+$1.count};return [b.reduce(0){$0+$1.r*$1.count}/total,b.reduce(0){$0+$1.g*$1.count}/total,b.reduce(0){$0+$1.b*$1.count}/total]}
while palette.count<256 {palette.append(palette.last!)}
var cache=[Int](repeating:-1,count:32768)
func index(_ r:UInt8,_ g:UInt8,_ b:UInt8)->UInt8 {
 if r==0 && g==0 && b==0 {return 1}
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
let previewFrames=[0,100,120,140,180,200,240,280,320,400,420,440,470,500,600,750]
if CommandLine.arguments.contains("--preview") {
 for f in previewFrames {png(frame(f),"preview-rig-final-\(f).png")}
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

 if f%50==0 {print("Rendered \(f)/\(n)");fflush(stdout)}
}
byte(0x3B)
let out=outputFolder.appendingPathComponent("rank-1-aquarium-v3.gif")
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
for (label,r) in [("writing",CGRect(x:110,y:1450,width:75,height:100)),("deskLamp",CGRect(x:150,y:1320,width:100,height:120))] {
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
var coffeeStarts:[Int]=[]
var wasDrinking=false
for f in 0..<n {
 let drinking=coffeeState(Double(f)/Double(fps)) != nil
 if drinking && !wasDrinking {coffeeStarts.append(f)}
 wasDrinking=drinking
}
precondition(coffeeStarts.count==2 && coffeeStarts[1]-coffeeStarts[0]==fps*20,"Coffee must begin every twenty seconds")
// Verify the encoded result, including opaque black outside the reveal.
for f in [0,400,799] {
 let decoded=CGImageSourceCreateImageAtIndex(check,f,nil)!
 var pixels=[UInt8](repeating:0,count:w*h*4)
 pixels.withUnsafeMutableBytes {b in
  let ctx=CGContext(data:b.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:cs,bitmapInfo:bi)!
  ctx.draw(decoded,in:CGRect(x:0,y:0,width:w,height:h))
 }
 for k in 0..<w*h where rankOneMask[k]==0 {
  let i=k*4
  // ImageIO returns raw delta frames. Transparent pixels on later frames retain
  // the first frame's opaque black because GIF disposal is set to keep.
  precondition(pixels[i]==0 && pixels[i+1]==0 && pixels[i+2]==0 && (f>0 || pixels[i+3]==255),"Unrevealed scene must stay black")
 }
}
for f in [0,140,200,440,600] {
 let pose=frame(f)
 for y in Int(1460*sy)..<Int(1490*sy) {for x in Int(60*sx)..<Int(100*sx) {
  let i=(y*w+x)*4
  precondition((0..<3).allSatisfy{pose[i+$0]==still[i+$0]},"Fixed jacket texture changed")
 }}
}
let report:[String:Any]=["rank":1,"revealed":"lower-left keeper and desk only","featheredBlackMask":true,"fixedTorso":true,"leftHandPinned":true,"coffeeIntervalSeconds":20,"frames":n,"durationSeconds":seconds,"bytes":gif.count,"changedPixelsByRegion":regions,"loopSeamMeanDifference":seam,"normalFrameMeanDifference":step]
try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:outputFolder.appendingPathComponent("verification.json"))
print("Verified \(w)x\(h), \(n) frames, \(seconds) s, seamless periodic state, \(gif.count) bytes")
print(out.path)
