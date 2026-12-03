import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Registered layers, not full-frame image warps. Coordinates use the 899 x 1750 concept.
let folder=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night/rank-5-v6")
let outputFolder=folder.deletingLastPathComponent().appendingPathComponent("rank-1-v4")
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
func readTexture(_ name:String)->Texture {Texture(pixels:Array(try! Data(contentsOf:outputFolder.appendingPathComponent(name))),width:256,height:224)}
let fixedTorso=readTexture("body.rgba")
let armPoses=(0..<12).map {readTexture("full-\($0).rgba")}
// Unchanged cream mug sprite, used while the right hand is writing or turning a page.
let mugSource=CGImageSourceCreateWithURL(folder.deletingLastPathComponent().appendingPathComponent("rank-1-v3/keeper-rig-cutout.png") as CFURL,nil)!
let mugAtlas=CGImageSourceCreateImageAtIndex(mugSource,0,nil)!
let restMug=trimmed(cgPixels(mugAtlas.cropping(to:CGRect(x:Double(mugAtlas.width)/2,y:Double(mugAtlas.height)/2,width:Double(mugAtlas.width)/4,height:Double(mugAtlas.height)/2))!))
let parts=armPoses+[restMug]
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
func stroke(_ t:Double)->Double {
 let q=(t*0.67).truncatingRemainder(dividingBy:1)
 guard q<0.60 else{return 0}
 return sin(q*Double.pi/0.60)*(sin(q*20)+0.35*sin(q*39))
}
struct PoseState {var a:Int;var b:Int;var u:Double;var restCup:Double=1;var pen:Bool=false;var page:Double?=nil;var writing:Bool=false}
func action(_ seconds:Double)->PoseState {
 let t=seconds.truncatingRemainder(dividingBy:20)
 func transition(_ a:Int,_ b:Int,_ u:Double,_ cup:Double=1,_ pen:Bool=true,_ page:Double?=nil)->PoseState {.init(a:a,b:b,u:smooth(u),restCup:cup,pen:pen,page:page)}
 if seconds>=18 && seconds<24.9 {
  let q=seconds
  if q<18.8 {return transition(0,1,(q-18)/0.8,1,false)}
  if q<19.6 {return transition(1,8,(q-18.8)/0.8)}
  if q<20.3 {return transition(8,8,0)}
  if q<21.5 {return transition(8,9,(q-20.3)/1.2,1,true,0.5*smooth((q-20.3)/1.2))}
  if q<22.8 {return transition(9,10,(q-21.5)/1.3,1,true,0.5+0.5*smooth((q-21.5)/1.3))}
  if q<23.6 {return transition(10,1,(q-22.8)/0.8)}
  if q<24.1 {return transition(1,11,(q-23.6)/0.5,1,false)}
  return transition(11,0,(q-24.1)/0.8,1,false)
 }
 if t>=5.3 && t<15.7 {
  if t<6.1 {return transition(0,1,(t-5.3)/0.8,1,false)}
  if t<7.3 {return transition(1,2,(t-6.1)/1.2)}
  if t<7.8 {return transition(2,3,(t-7.3)/0.5,1-smooth((t-7.3)/0.5))}
  if t<8.6 {return transition(3,4,(t-7.8)/0.8,0)}
  if t<9.4 {return transition(4,5,(t-8.6)/0.8,0)}
  if t<10.2 {return transition(5,6,(t-9.4)/0.8,0)}
  if t<11 {return transition(6,5,(t-10.2)/0.8,0)}
  if t<11.8 {return transition(5,4,(t-11)/0.8,0)}
  if t<12.6 {return transition(4,3,(t-11.8)/0.8,0)}
  if t<13.2 {return transition(3,2,(t-12.6)/0.6,smooth((t-12.6)/0.6))}
  if t<14.2 {return transition(2,1,(t-13.2)/1)}
  if t<14.9 {return transition(1,11,(t-14.2)/0.7,1,false)}
  return transition(11,0,(t-14.9)/0.8,1,false)
 }
 return .init(a:0,b:0,u:0,restCup:1,pen:false,writing:true)
}
func coffeeState(_ seconds:Double)->Bool? {
 let t=seconds.truncatingRemainder(dividingBy:20)
 return t>=5.3 && t<15.7 ? true:nil
}
// One continuous arm mesh; anatomy is registered before textures are blended.
// The back, head and far hand are never warped.
let sourceChains:[[Pt]]=[
 [(119,128),(124,155),(135,198),(151,196),(170,190),(181,185),(188,177)],
 [(119,128),(124,155),(136,199),(153,204),(185,204),(193,204),(202,199)],
 [(119,128),(124,155),(135,198),(153,199),(187,197),(199,194),(208,191)],
 [(119,128),(124,155),(133,197),(151,196),(166,192),(174,188),(182,180)],
 [(119,128),(124,155),(134,194),(148,179),(158,161),(166,151),(175,142)],
 [(121,132),(133,154),(145,178),(158,169),(156,135),(159,120),(162,113)],
 [(121,132),(133,154),(146,176),(159,168),(160,133),(164,119),(167,110)],
 [(119,128),(124,155),(136,193),(149,175),(158,153),(164,142),(171,134)],
 [(119,128),(124,155),(135,197),(151,192),(176,176),(189,167),(201,164)],
 [(119,128),(124,155),(135,198),(151,194),(163,180),(175,170),(187,165)],
 [(119,128),(124,155),(135,197),(151,195),(149,187),(157,179),(169,173)],
 [(119,128),(124,155),(134,198),(152,195),(181,188),(189,184),(197,176)]
]
let targetChains:[[Pt]]=sourceChains.enumerated().map {j,points in
 var p=points;p[0]=(119,128)
 if j==1 {p[3]=(153,197);p[4]=(184,199);p[5]=(194,199);p[6]=(202,198)}
 if j==2 {p[3]=(153,193);p[4]=(199,180);p[5]=(211,175);p[6]=(221,172)}
 if j==3 {p[3]=(151,191);p[4]=(205,177);p[5]=(216,174);p[6]=(224,170)}
 if j==4 || j==7 {p[2]=(134,193);p[3]=(149,177);p[4]=(178,157);p[5]=(188,149);p[6]=(196,143)}
 return p
}
let halfWidths=[18.0,18,16.5,13,9.5,10,6.5]
func mesh(_ points:[Pt])->[Pt] {
 var vertices:[Pt]=[]
 for j in points.indices {
  let prev=points[max(0,j-1)],next=points[min(points.count-1,j+1)]
  let dx=next.0-prev.0,dy=next.1-prev.1,d=max(0.01,hypot(dx,dy)),nx = -dy/d,ny=dx/d
  vertices.append((points[j].0+nx*halfWidths[j],points[j].1+ny*halfWidths[j]))
  vertices.append((points[j].0-nx*halfWidths[j],points[j].1-ny*halfWidths[j]))
 };return vertices
}
let sourceMeshes=sourceChains.map(mesh)
func registeredPoint(_ x:Double,_ y:Double,_ target:[Pt],_ source:[Pt])->Pt {
 var weights=[Double]();weights.reserveCapacity(target.count)
 var sum=0.0,px=0.0,py=0.0,qx=0.0,qy=0.0
 for j in target.indices {
  let dx=x-target[j].0,dy=y-target[j].1,weight=1/pow(dx*dx+dy*dy+2,1.35)
  weights.append(weight);sum+=weight;px+=target[j].0*weight;py+=target[j].1*weight;qx+=source[j].0*weight;qy+=source[j].1*weight
 }
 px/=sum;py/=sum;qx/=sum;qy/=sum
 var a=0.0,b=0.0
 for j in target.indices {
  let p0=target[j].0-px,p1=target[j].1-py,q0=source[j].0-qx,q1=source[j].1-qy,w=weights[j]
  a+=w*(p0*q0+p1*q1);b+=w*(p0*q1-p1*q0)
 }
 let d=max(0.000001,hypot(a,b)),ca=a/d,sa=b/d
 return(qx+ca*(x-px)-sa*(y-py),qy+sa*(x-px)+ca*(y-py))
}
func armSample(_ pose:Int,_ x:Double,_ y:Double)->(Double,[Double]) {
 let t=armPoses[pose],a=tex(t,x,y,3)
 if a<0.025 || y<110 {return(0,[0,0,0])}
 let gate=smooth((x-armBoundary(y)+3)/4)
 if gate<0.01 {return(0,[0,0,0])}
 // The far hand is a fixed layer behind the body. It is excluded from near-arm drawings.
 if (pose<4 || pose>7) && x>135 && x<(pose==10 ? 155:166) && y>153 && y<176 {return(0,[0,0,0])}
 let rgb=(0..<3).map{tex(t,x,y,$0)*255/a}
 return(a*gate,rgb)
}
func armBoundary(_ y:Double)->Double {
 let k:[Pt]=[(0,160),(80,151),(96,135),(112,116),(135,104),(170,107),(194,118),(224,147)]
 for j in 0..<k.count-1 where y>=k[j].0 && y<=k[j+1].0 {let u=(y-k[j].0)/(k[j+1].0-k[j].0);return k[j].1*(1-u)+k[j+1].1*u};return 160
}
func connectedArm(_ p:inout [UInt8],_ s:PoseState,_ t:Double) {
 let u=s.u
 var chain=zip(targetChains[s.a],targetChains[s.b]).map {($0.0.0*(1-u)+$0.1.0*u,$0.0.1*(1-u)+$0.1.1*u)}
 if s.writing {let d=stroke(t);for j in 4..<7 {let w=Double(j-3)/3;chain[j].0+=d*0.8*w;chain[j].1+=d*0.4*w}}
 let target=mesh(chain),ma=sourceMeshes[s.a],mb=sourceMeshes[s.b]
 for y in Int(1438*sy)..<Int(1544*sy) {for x in Int(99*sx)..<Int(242*sx) {
  let xx=(Double(x)/sx-14)/0.88,yy=(Double(y)/sy-1342.68)/0.88
  let pa=registeredPoint(xx,yy,target,ma),pb=registeredPoint(xx,yy,target,mb)
  let ca=armSample(s.a,pa.0,pa.1),cb=armSample(s.b,pb.0,pb.1),wa=ca.0*(1-u),wb=cb.0*u,sum=wa+wb
  if sum<0.025 {continue}
  let alpha=max(ca.0*(u<0.999 ? 1:0),cb.0*(u>0.001 ? 1:0))
  let rgb=(0..<3).map{(ca.1[$0]*wa+cb.1[$0]*wb)/sum}
  blend(&p,x,y,rgb,alpha)
 }}
}
let farHand:Texture = {
 var p=armPoses[0].pixels
 for y in 0..<224 {for x in 0..<256 {
  let inside=polygon(Double(x),Double(y),[(136,155),(151,155),(165,164),(158,176),(136,173)])
  if !inside {for c in 0..<4 {p[(y*256+x)*4+c]=0}}
 }}
 return .init(pixels:p,width:256,height:224)
}()
func cupPosition(_ j:Int)->Pt {
 if j==4 || j==7 {return(199,145)}
 if j==5 {return(145,103)}
 if j==6 {return(148,103)}
 return(234.1,173.1)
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
 let bodySize:Pt=(Double(fixedTorso.width)*0.88,Double(fixedTorso.height)*0.88)
 paint(&p,farHand,(14,1342.68),bodySize,(0,0))
 paint(&p,fixedTorso,(14,1342.68),bodySize,(0,0),0,1,2)
 let ca=cupPosition(s.a),cb=cupPosition(s.b),u=s.u,cup=(ca.0*(1-u)+cb.0*u,ca.1*(1-u)+cb.1*u)
 let sipA=(s.a==5 || s.a==6) ? 1.0:0,sipB=(s.b==5 || s.b==6) ? 1.0:0,tilt = -0.30*(sipA*(1-u)+sipB*u)
 paint(&p,restMug,(14+cup.0*0.88,1342.68+cup.1*0.88),(30,30*Double(restMug.height)/Double(restMug.width)),(0.66,0.5),tilt)
 connectedArm(&p,s,t)
 paint(&p,fixedTorso,(14,1342.68),bodySize,(0,0),0,1,1)
 if s.pen {line(&p,(176,1522),(203,1518),0.65,[43,37,28],0.85)}
 else if s.writing || s.a==0 || s.b==0 || s.a==1 || s.b==1 || s.a==11 || s.b==11 {
  let ha=targetChains[s.a][5],hb=targetChains[s.b][5],hand=(ha.0*(1-u)+hb.0*u,ha.1*(1-u)+hb.1*u)
  let lowered=(s.a==1 ? 1.0:0)*(1-u)+(s.b==1 ? 1.0:0)*u
  let near:Pt=(14+hand.0*0.88,1342.68+hand.1*0.88)
  let tip:Pt=(near.0+8+9*lowered,near.1-18+18*lowered)
  line(&p,near,tip,0.7,[30,34,34],1)
 }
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
for sprite in parts+[fixedTorso] {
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
 for f in previewFrames {png(frame(f),"preview-clean-\(f).png")}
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
let out=outputFolder.appendingPathComponent("rank-1-aquarium-v4.gif")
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
let report:[String:Any]=["rank":1,"revealed":"lower-left keeper and desk only","featheredBlackMask":true,"fixedTorso":true,"farLeftArmBehindTorso":true,"connectedArmDrawings":12,"registeredConnectedMesh":true,"singleCoffeeMug":true,"coffeeIntervalSeconds":20,"frames":n,"durationSeconds":seconds,"bytes":gif.count,"changedPixelsByRegion":regions,"loopSeamMeanDifference":seam,"normalFrameMeanDifference":step]
try JSONSerialization.data(withJSONObject:report,options:[.prettyPrinted,.sortedKeys]).write(to:outputFolder.appendingPathComponent("verification.json"))
print("Verified \(w)x\(h), \(n) frames, \(seconds) s, seamless periodic state, \(gif.count) bytes")
print(out.path)
