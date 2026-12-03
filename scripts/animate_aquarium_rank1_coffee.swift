import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Whole, connected arm drawings in the actual approved composition.
// All generated alpha masks retain canvas coordinates. No detached upper/lower arm rig.
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night")
let out=root.appendingPathComponent("rank-1-coffee-v1")
let cs=CGColorSpaceCreateDeviceRGB(),bi=CGImageAlphaInfo.premultipliedLast.rawValue
let fps=20,count=400,iw=588,ih=668
struct Raster {var pixels:[UInt8];let width:Int,height:Int}
typealias Pt=(Double,Double)
func clamp(_ v:Double)->Double {max(0,min(1,v))}
func smooth(_ v:Double)->Double {let q=clamp(v);return q*q*(3-2*q)}
func image(_ p:Raster)->CGImage {CGImage(width:p.width,height:p.height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:p.width*4,space:cs,bitmapInfo:CGBitmapInfo(rawValue:bi),provider:CGDataProvider(data:Data(p.pixels) as CFData)!,decode:nil,shouldInterpolate:false,intent:.defaultIntent)!}
func read(_ path:URL)->Raster {
 let source=CGImageSourceCreateWithURL(path as CFURL,nil)!,im=CGImageSourceCreateImageAtIndex(source,0,nil)!
 var p=[UInt8](repeating:0,count:iw*ih*4)
 p.withUnsafeMutableBytes {b in let c=CGContext(data:b.baseAddress,width:iw,height:ih,bitsPerComponent:8,bytesPerRow:iw*4,space:cs,bitmapInfo:bi)!;c.interpolationQuality = .high;c.draw(im,in:CGRect(x:0,y:0,width:iw,height:ih))}
 return .init(pixels:p,width:iw,height:ih)
}
let original=read(root.appendingPathComponent("rank-1-reset-v1/writing-pose-pixel-v2.png"))
let plate=read(out.appendingPathComponent("arm-and-mug-removed.png"))
func polygon(_ x:Double,_ y:Double,_ points:[Pt])->Bool {
 var inside=false
 for j in points.indices {let a=points[j],b=points[(j+1)%points.count];if (a.1>y) != (b.1>y),x<(b.0-a.0)*(y-a.1)/(b.1-a.1)+a.0 {inside.toggle()}}
 return inside
}
func segmentDistance(_ x:Double,_ y:Double,_ a:Pt,_ b:Pt)->Double {
 let dx=b.0-a.0,dy=b.1-a.1,u=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
 return hypot(x-a.0-u*dx,y-a.1-u*dy)
}
// Full-scene key drawings are cut locally; detached sprites are not used.
let poseNames=["writing","pen-placed","mug-released","mug-grasped","mug-half-raised","mug-at-mouth"]
let armOutlines:[[Pt]]=[
 [(297,481),(326,472),(350,486),(363,510),(366,554),(377,587),(378,614),(397,632),(430,631),(449,623),(462,614),(464,601),(467,593),(478,581),(486,577),(494,576),(502,576),(508,575),(515,579),(518,585),(519,591),(523,592),(523,601),(519,608),(522,613),(523,620),(519,627),(512,631),(503,637),(492,639),(481,641),(468,648),(446,666),(424,684),(408,697),(392,714),(370,722),(345,716),(321,705),(304,689),(287,653),(277,611),(272,568),(276,528),(284,503)],
 [(300,483),(330,474),(349,485),(354,512),(352,552),(347,579),(347,606),(354,625),(373,628),(401,613),(423,596),(444,580),(463,575),(482,576),(497,582),(508,591),(514,598),(512,604),(506,606),(510,612),(508,618),(498,620),(487,618),(477,617),(463,622),(450,635),(428,646),(403,664),(380,678),(359,691),(349,708),(330,724),(310,726),(288,715),(276,691),(270,658),(269,620),(272,578),(278,532),(286,503)],
 [(298,482),(328,473),(349,488),(362,514),(365,553),(367,576),(378,597),(388,618),(408,635),(435,642),(469,642),(509,633),(546,625),(565,609),(582,595),(598,585),(613,581),(629,585),(642,593),(649,601),(649,606),(642,609),(633,605),(621,603),(613,606),(631,610),(642,616),(645,622),(640,626),(625,620),(612,620),(628,627),(636,633),(634,639),(626,640),(614,633),(603,632),(611,644),(610,649),(602,650),(585,642),(566,654),(545,667),(505,679),(466,688),(433,696),(407,707),(380,717),(355,716),(334,706),(310,684),(291,650),(280,610),(275,568),(280,529),(287,501)],
 [(297,482),(328,473),(350,488),(363,515),(367,554),(366,582),(378,605),(394,628),(422,644),(454,646),(481,646),(511,631),(535,614),(551,603),(569,594),(588,589),(603,583),(613,576),(637,573),(656,579),(670,586),(671,627),(665,640),(643,646),(618,644),(605,637),(598,629),(594,636),(584,642),(561,650),(535,661),(510,672),(490,683),(468,694),(441,706),(408,717),(378,724),(351,714),(326,699),(307,678),(289,642),(278,603),(274,561),(279,525),(288,501)],
 [(315,464),(339,459),(358,469),(372,489),(378,521),(378,540),(386,514),(393,485),(402,454),(412,436),(427,421),(440,411),(450,411),(456,414),(455,422),(446,429),(454,432),(456,441),(453,450),(446,462),(433,474),(423,483),(419,507),(413,535),(410,564),(400,615),(388,638),(369,659),(346,668),(325,661),(307,646),(295,619),(288,588),(286,552),(291,514),(301,484)],
 [(347,469),(369,466),(388,479),(403,501),(406,538),(413,555),(425,566),(438,539),(449,512),(456,487),(467,466),(470,441),(470,422),(478,407),(489,409),(501,416),(515,429),(523,442),(526,454),(522,467),(514,478),(506,488),(499,513),(491,543),(485,570),(480,592),(471,617),(449,650),(426,667),(404,673),(381,664),(362,649),(350,623),(342,590),(337,553),(336,518),(338,488)]
].map{$0.map{($0.0/2,$0.1/2)}}
let extraOutlines:[Int:[[Pt]]]=[
 4:[[(444,414),(451,404),(464,397),(484,396),(501,400),(512,405),(514,452),(510,460),(498,464),(474,465),(458,460),(450,447)]],
 5:[[(418,399),(421,390),(434,384),(454,382),(470,385),(479,392),(482,406),(479,420),(473,440),(463,453),(441,454),(429,449),(423,437)]]
].mapValues{$0.map{$0.map{($0.0/2,$0.1/2)}}}
let mugOutlines:[Int:[Pt]]=[
 3:[(607,588),(613,578),(625,573),(647,573),(662,579),(671,586),(671,627),(666,640),(653,646),(624,645),(613,639),(607,626)],
 4:[(454,411),(460,402),(472,396),(488,396),(505,401),(514,407),(515,451),(510,462),(497,466),(475,466),(458,460),(453,446)],
 5:[(417,399),(420,390),(434,383),(454,381),(470,385),(480,391),(483,406),(480,421),(474,441),(464,454),(441,455),(428,449),(422,437)]
].mapValues{$0.map{($0.0/2,$0.1/2)}}
let scenes=poseNames.enumerated().map{i,name in i==0 ? original:read(out.appendingPathComponent("\(name)-scene.png"))}
let mugs:[Int:Raster]=Dictionary(uniqueKeysWithValues:mugOutlines.map{index,outline in
 var p=[UInt8](repeating:0,count:iw*ih*4)
 for y in 180..<330 {for x in 190..<345 where polygon(Double(x),Double(y),outline) {let k=(y*iw+x)*4;for c in 0..<4 {p[k+c]=scenes[index].pixels[k+c]}}}
 return(index,Raster(pixels:p,width:iw,height:ih))
})
let poses:[Raster]=poseNames.enumerated().map {index,name in
 let scene=scenes[index]
 var p=[UInt8](repeating:0,count:iw*ih*4)
 let outlines=[armOutlines[index]]+(extraOutlines[index] ?? [])
 for y in 180..<370 {for x in 125..<355 {
  let xx=Double(x),yy=Double(y),i=(y*iw+x)*4
  var distance=Double.greatestFiniteMagnitude
  for outline in outlines {for j in outline.indices {distance=min(distance,segmentDistance(xx,yy,outline[j],outline[(j+1)%outline.count]))}}
  let inside=outlines.contains{polygon(xx,yy,$0)},alpha=inside ? 1.0:clamp(0.9-distance)
  if let cup=mugOutlines[index],polygon(xx,yy,cup) {continue}
  if alpha>0 {for c in 0..<3 {p[i+c]=UInt8(Double(scene.pixels[i+c])*alpha)};p[i+3]=UInt8(255*alpha)}
 }}
 return .init(pixels:p,width:iw,height:ih)
}
let oldPen:[Pt]=[(518,543),(521,547),(521,553),(518,559),(513,566),(507,574),(502,580),(496,586),(491,590),(486,593),(481,591),(484,585),(486,578),(491,570),(497,562),(505,550),(510,545)].map{($0.0/2,$0.1/2)}
let underlay:Raster = {
 var p=original.pixels
 for y in 0..<ih {for x in 0..<iw {
  let k=y*iw+x,i=k*4
  var arm=false
  if x>=140 && x<275 && y>=220 && y<365 {
   for yy in max(0,y-1)...min(ih-1,y+1) {for xx in max(0,x-1)...min(iw-1,x+1) {if poses[0].pixels[(yy*iw+xx)*4+3]>50 {arm=true}}}
  }
  let pen=polygon(Double(x),Double(y),oldPen)
  let mug=x>=285 && x<335 && y>=284 && y<326
  if arm || pen || mug {for c in 0..<3 {p[i+c]=plate.pixels[i+c]}}
 }}
 return .init(pixels:p,width:iw,height:ih)
}()
func sample(_ p:Raster,_ x:Double,_ y:Double,_ channel:Int)->Double {
 guard x>=0,y>=0,x<Double(p.width-1),y<Double(p.height-1) else{return 0}
 let xx=Int(x),yy=Int(y),fx=x-Double(xx),fy=y-Double(yy),i=(yy*p.width+xx)*4+channel
 return Double(p.pixels[i])*(1-fx)*(1-fy)+Double(p.pixels[i+4])*fx*(1-fy)+Double(p.pixels[i+p.width*4])*(1-fx)*fy+Double(p.pixels[i+p.width*4+4])*fx*fy
}
// Shoulder, upper-arm/elbow, cuff, wrist, grip, and cup center in source-scene pixels.
let landmarks:[[Pt]]=[
 [(330,495),(350,675),(398,663),(454,643),(496,602),(620,610)],
 [(330,495),(302,680),(348,668),(414,638),(474,600),(620,610)],
 [(330,495),(370,680),(430,667),(555,650),(610,610),(620,610)],
 [(330,495),(375,680),(485,666),(539,637),(585,617),(637,610)],
 [(350,480),(345,635),(391,559),(411,501),(438,444),(481,431)],
 [(382,488),(410,638),(455,587),(480,512),(500,444),(449,422)]
].map{$0.map{($0.0/2,$0.1/2)}}
let desiredLandmarks:[[Pt]]=landmarks.enumerated().map {i,a in
 var v=a
 if i==2 {v[3].0-=12;v[4].0-=20}
 if i==3 {for j in 3...5 {v[j].0-=8.5}}
 if i==4 {v=v.map{($0.0-12.5,$0.1+7.5)}}
 if i==5 {v=v.map{($0.0-26,$0.1+3.5)}}
 v[0]=(165,247.5)
 return v
}
let cupAngles=[0.0,0,0,0,0,-0.10]
func controls(_ pose:Int,_ list:[[Pt]])->[Pt] {
 var a=Array(list[pose].prefix(5)),center=list[pose][5]
 let ca=cos(cupAngles[pose]),sa=sin(cupAngles[pose])
 a.append(center)
 for d:Pt in [(19,0),(-19,0),(0,17),(0,-17)] {a.append((center.0+ca*d.0-sa*d.1,center.1+sa*d.0+ca*d.1))}
 return a
}
let sourceControls=(0..<6).map{controls($0,landmarks)}
let desiredControls=(0..<6).map{controls($0,desiredLandmarks)}
struct State {let a:Int,b:Int;let u:Double;let writing:Bool}
func state(_ t:Double)->State {
 func tr(_ a:Int,_ b:Int,_ v:Double)->State {.init(a:a,b:b,u:smooth(v),writing:false)}
 if t<5.4 || t>=16.2 {return .init(a:0,b:0,u:0,writing:true)}
 if t<6.3 {return tr(0,1,(t-5.4)/0.9)}
 if t<6.6 {return tr(1,1,0)}
 if t<7.6 {return tr(1,2,(t-6.6)/1)}
 if t<8.0 {return tr(2,3,(t-7.6)/0.4)}
 if t<9.0 {return tr(3,4,t-8.0)}
 if t<10.0 {return tr(4,5,t-9.0)}
 if t<11.6 {return tr(5,5,0)}
 if t<12.6 {return tr(5,4,t-11.6)}
 if t<13.6 {return tr(4,3,t-12.6)}
 if t<14.0 {return tr(3,3,0)}
 if t<14.4 {return tr(3,2,(t-14.0)/0.4)}
 if t<15.4 {return tr(2,1,t-14.4)}
 return tr(1,0,(t-15.4)/0.8)
}
func registered(_ x:Double,_ y:Double,_ target:[Pt],_ source:[Pt])->Pt {
 var sum=0.0,px=0.0,py=0.0,qx=0.0,qy=0.0
 for j in target.indices {let dx=x-target[j].0,dy=y-target[j].1,w=1/pow(dx*dx+dy*dy+0.8,1.4);sum+=w;px+=target[j].0*w;py+=target[j].1*w;qx+=source[j].0*w;qy+=source[j].1*w}
 px/=sum;py/=sum;qx/=sum;qy/=sum
 var a=0.0,b=0.0
 for j in target.indices {let dx=x-target[j].0,dy=y-target[j].1,w=1/pow(dx*dx+dy*dy+0.8,1.4),p0=target[j].0-px,p1=target[j].1-py,q0=source[j].0-qx,q1=source[j].1-qy;a+=w*(p0*q0+p1*q1);b+=w*(p0*q1-p1*q0)}
 let d=max(0.000001,hypot(a,b)),ca=a/d,sa=b/d
 return(qx+ca*(x-px)-sa*(y-py),qy+sa*(x-px)+ca*(y-py))
}
func blend(_ p:inout [UInt8],_ x:Int,_ y:Int,_ rgb:[Double],_ alpha:Double) {
 guard x>=0,y>=0,x<iw,y<ih else{return}
 let a=clamp(alpha),i=(y*iw+x)*4
 for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1-a)+rgb[c]*a)))}
}
func line(_ p:inout [UInt8],_ a:Pt,_ b:Pt,_ r:Double,_ color:[Double]) {
 let x0=max(0,Int(min(a.0,b.0)-r-1)),x1=min(iw-1,Int(max(a.0,b.0)+r+1)),y0=max(0,Int(min(a.1,b.1)-r-1)),y1=min(ih-1,Int(max(a.1,b.1)+r+1))
 for y in y0...y1 {for x in x0...x1 {let d=segmentDistance(Double(x),Double(y),a,b);blend(&p,x,y,color,clamp(r+0.5-d))}}
}
func writingOffset(_ t:Double)->Pt {
 let q=t.truncatingRemainder(dividingBy:4),envelope=smooth(q/0.25)*smooth((2.9-q)/0.35)
 return((1.1*sin(q*11)+0.45*sin(q*23))*envelope,(0.65*sin(q*14)+0.25*sin(q*31))*envelope)
}
func sourceFrame(_ f:Int)->Raster {
 let t=Double(f%count)/Double(fps),s=state(t),u=s.u
 let ca=sourceControls[s.a],cb=sourceControls[s.b]
 var target=zip(desiredControls[s.a],desiredControls[s.b]).map{($0.0.0*(1-u)+$0.1.0*u,$0.0.1*(1-u)+$0.1.1*u)}
 let offset=s.writing ? writingOffset(t):(0.0,0.0)
 if s.writing {target[3].0+=offset.0*0.4;target[3].1+=offset.1*0.4;target[4].0+=offset.0;target[4].1+=offset.1}
 var p=underlay.pixels
 let held=s.a>=3 && s.b>=3 || (s.a>=3 ? u<0.5:(s.b>=3 && u>=0.5))
 if !held {for y in 284..<326 {for x in 285..<335 {let i=(y*iw+x)*4;for c in 0..<3 {p[i+c]=original.pixels[i+c]}}}}
 let penHeldA=s.a==0 ? 1.0:0,penHeldB=s.b==0 ? 1.0:0,penHeld=penHeldA*(1-u)+penHeldB*u
 let penCenter:Pt=((246*(1-penHeld)+248*penHeld)+offset.0,(313.5*(1-penHeld)+292.75*penHeld)+offset.1)
 let angle = -0.195*(1-penHeld)-1.114*penHeld,half=19.5+0.7*penHeld
 let tip:Pt=(penCenter.0-cos(angle)*half,penCenter.1-sin(angle)*half),cap:Pt=(penCenter.0+cos(angle)*half,penCenter.1+sin(angle)*half)
 line(&p,tip,cap,1.7,[23,28,40]);line(&p,(tip.0+0.8,tip.1-0.8),(cap.0+0.8,cap.1-0.8),0.45,[81,87,102])
 // The mug is a rigid prop. It never goes through the nonlinear arm warp.
 if held {
  let pose=(u<0.5 ? s.a:s.b),key=max(3,pose),mug=mugs[key]!,from=landmarks[key][5],to=target[5]
  let angle=(cupAngles[s.a]*(1-u)+cupAngles[s.b]*u)-cupAngles[key],co=cos(angle),si=sin(angle)
  for y in max(165,Int(to.1)-30)..<min(366,Int(to.1)+30) {for x in max(143,Int(to.0)-32)..<min(355,Int(to.0)+32) {
   let dx=Double(x)-to.0,dy=Double(y)-to.1,sx=from.0+co*dx+si*dy,sy=from.1-si*dx+co*dy,a=sample(mug,sx,sy,3)/255
   if a>0.01 {let rgb=(0..<3).map{sample(mug,sx,sy,$0)/a};blend(&p,x,y,rgb,a)}
  }}
 }
 // One opaque connected arm drawing per frame; no translucent double limbs.
 let key=u<0.5 ? s.a:s.b,control=sourceControls[key]
 for y in 165..<366 {for x in 143..<355 {
  let pt=registered(Double(x),Double(y),target,control),alpha=sample(poses[key],pt.0,pt.1,3)/255
  if alpha<0.012 {continue}
  let rgb=(0..<3).map{sample(poses[key],pt.0,pt.1,$0)/alpha}
  blend(&p,x,y,rgb,alpha)
 }}
 return .init(pixels:p,width:iw,height:ih)
}
func resize(_ p:Raster,_ w:Int,_ h:Int)->Raster {
 var out=[UInt8](repeating:0,count:w*h*4)
 for y in 0..<h {for x in 0..<w {let xx=(Double(x)+0.5)*Double(p.width)/Double(w)-0.5,yy=(Double(y)+0.5)*Double(p.height)/Double(h)-0.5,i=(y*w+x)*4;for c in 0..<3 {out[i+c]=UInt8(max(0,min(255,sample(p,max(0,xx),max(0,yy),c))))};out[i+3]=255}}
 return .init(pixels:out,width:w,height:h)
}
func preview(_ f:Int)->Raster {resize(sourceFrame(f),768,873)}
func rankOne(_ f:Int)->Raster {
 let local=resize(sourceFrame(f),264,300),w=576,h=1120
 var p=[UInt8](repeating:0,count:w*h*4);for k in 0..<w*h {p[k*4+3]=255}
 for y in 0..<300 {for x in 0..<264 {let a=smooth(Double(y)/16)*smooth(Double(263-x)/18);for c in 0..<3 {p[((y+820)*w+x)*4+c]=UInt8(Double(local.pixels[(y*264+x)*4+c])*a)}}}
 return .init(pixels:p,width:w,height:h)
}
func png(_ p:Raster,_ name:String) {let d=CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!;CGImageDestinationAddImage(d,image(p),nil);precondition(CGImageDestinationFinalize(d))}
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
 precondition(abs(duration-20)<0.001)
 return gif.count
}

if CommandLine.arguments.contains("--preview") {
 for f in [0,117,126,142,156,170,180,190,200,216,242,262,280,288,298,316,324] {png(preview(f),"coffee-qa3-\(f).png")}
 print("Coffee keyframes ready");exit(0)
}
let first=sourceFrame(0),last=sourceFrame(count)
precondition(first.pixels==last.pixels)
for f in [126,160,180,216,252,280,308] {let p=sourceFrame(f);for y in 0..<ih {for x in 0..<iw where x<140 || x>=355 || y<165 || y>=366 {let i=(y*iw+x)*4;precondition((0..<3).allSatisfy{p.pixels[i+$0]==original.pixels[i+$0]},"Unrelated scene pixels changed")}}}
let closeBytes=try encode("coffee-sequence-closeup-v1.gif",preview)
let fullBytes=try encode("rank-1-coffee-sequence-v1.gif",rankOne)
let verification:[String:Any]=["frames":count,"fps":fps,"durationSeconds":20,"coffeeIntervalSeconds":20,"fullSceneArmKeyDrawings":6,"headBackLegsFixed":true,"singlePen":true,"singleCup":true,"sequence":["write","place pen flat on notebook","release pen","grasp cup","raise cup to mouth","sip","return cup to desk","release cup","pick up pen","write again"],"closeupBytes":closeBytes,"fullBytes":fullBytes]
try JSONSerialization.data(withJSONObject:verification,options:[.prettyPrinted,.sortedKeys]).write(to:out.appendingPathComponent("verification.json"))
print("Verified 20-second / 400-frame coffee sequence")
