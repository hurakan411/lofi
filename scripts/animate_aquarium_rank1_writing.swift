import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Rebuild from the approved single still. Only its connected writing hand/forearm
// and pen move by a few source pixels; no generated person poses or body morphs.
let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/aquarium-night")
let out=root.appendingPathComponent("rank-1-writing-v1")
let cs=CGColorSpaceCreateDeviceRGB(),bi=CGImageAlphaInfo.premultipliedLast.rawValue
let fps=20,count=160,iw=1176,ih=1337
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
let plate=read(out.appendingPathComponent("hand-background-plate.png"))
func polygon(_ x:Double,_ y:Double,_ points:[Pt])->Bool {
 var inside=false
 for j in points.indices {let a=points[j],b=points[(j+1)%points.count];if (a.1>y) != (b.1>y),x<(b.0-a.0)*(y-a.1)/(b.1-a.1)+a.0 {inside.toggle()}}
 return inside
}
let skin:[Pt]=[(406,641),(430,631),(449,623),(462,614),(464,601),(467,593),(478,581),(486,577),(494,576),(502,576),(508,575),(515,579),(518,585),(519,591),(523,592),(523,601),(519,608),(522,613),(523,620),(519,627),(512,631),(503,637),(492,639),(481,641),(468,648),(446,666),(424,684),(408,697),(402,699),(401,688),(404,670),(406,650)]
let pen:[Pt]=[(518,543),(521,547),(521,553),(518,559),(513,566),(507,574),(502,580),(496,586),(491,590),(486,593),(481,591),(484,585),(486,578),(491,570),(497,562),(505,550),(510,545)]
func segmentDistance(_ x:Double,_ y:Double,_ a:Pt,_ b:Pt)->Double {
 let dx=b.0-a.0,dy=b.1-a.1,u=clamp(((x-a.0)*dx+(y-a.1)*dy)/(dx*dx+dy*dy))
 return hypot(x-a.0-u*dx,y-a.1-u*dy)
}
let mask:[Bool]=(0..<iw*ih).map {k in
 let x=Double(k%iw),y=Double(k/iw)
 if x<395 || x>533 || y<538 || y>705 {return false}
 let i=k*4,r=Double(original.pixels[i]),g=Double(original.pixels[i+1]),b=Double(original.pixels[i+2])
 let bluePen=(b>r*0.90 && b>g*0.90) || max(r,max(g,b))<70
 let penPixel=segmentDistance(x,y,(513,550),(483,590))<8 && bluePen
 if polygon(x,y,skin) || polygon(x,y,pen) || penPixel {return true}
 var edge=Double.greatestFiniteMagnitude
 for j in skin.indices {edge=min(edge,segmentDistance(x,y,skin[j],skin[(j+1)%skin.count]))}
 let delta=(0..<3).reduce(0){$0+abs(Int(original.pixels[i+$1])-Int(plate.pixels[i+$1]))}
 let outline=max(r,max(g,b))<130,skinTone=r>g*1.21 && r>b*1.30
 return edge<4 && delta>55 && (outline || skinTone)
}
let foreground:Raster = {
 var p=[UInt8](repeating:0,count:iw*ih*4)
 for k in mask.indices where mask[k] {let i=k*4;for c in 0..<3{p[i+c]=original.pixels[i+c]};p[i+3]=255}
 return .init(pixels:p,width:iw,height:ih)
}()
let underlay:Raster = {
 var p=original.pixels
 for k in mask.indices where mask[k] {let i=k*4;for c in 0..<3 {p[i+c]=plate.pixels[i+c]}}
 return .init(pixels:p,width:iw,height:ih)
}()
func sample(_ p:Raster,_ x:Double,_ y:Double,_ channel:Int)->Double {
 guard x>=0,y>=0,x<Double(p.width-1),y<Double(p.height-1) else{return 0}
 let xx=Int(x),yy=Int(y),fx=x-Double(xx),fy=y-Double(yy),i=(yy*p.width+xx)*4+channel
 return Double(p.pixels[i])*(1-fx)*(1-fy)+Double(p.pixels[i+4])*fx*(1-fy)+Double(p.pixels[i+p.width*4])*(1-fx)*fy+Double(p.pixels[i+p.width*4+4])*fx*fy
}
let path:[(Double,Pt)]=[(0,(0,0)),(0.16,(1.2,-0.8)),(0.30,(0.4,0.6)),(0.46,(1.6,0.1)),(0.63,(0.8,1.4)),(0.80,(2.4,0.8)),(0.99,(1.5,2.1)),(1.16,(3.0,1.6)),(1.36,(2.4,2.8)),(1.52,(3.8,2.2)),(1.72,(3.1,3.0)),(1.93,(4.6,2.6)),(2.14,(4.0,3.5)),(2.34,(5.5,3.1)),(2.58,(5.2,3.7)),(2.82,(6.2,3.6)),(3.02,(6.2,3.6)),(3.24,(5.6,1.8)),(3.64,(0.4,-1.2)),(4,(0,0))]
func motion(_ time:Double)->(Double,Double,Double) {
 let t=time.truncatingRemainder(dividingBy:4)
 let j=(0..<(path.count-1)).first {t>=path[$0].0 && t<=path[$0+1].0} ?? 0
 let a=path[j],b=path[j+1],before=path[max(0,j-1)],after=path[min(path.count-1,j+2)]
 let span=b.0-a.0,u=(t-a.0)/span,u2=u*u,u3=u2*u
 func value(_ axis:Int)->Double {
  let va=axis==0 ? a.1.0:a.1.1,vb=axis==0 ? b.1.0:b.1.1,v0=axis==0 ? before.1.0:before.1.1,v1=axis==0 ? after.1.0:after.1.1
  let m0=(vb-v0)/(b.0-before.0)*span,m1=(v1-va)/(after.0-a.0)*span
  return (2*u3-3*u2+1)*va+(u3-2*u2+u)*m0+(-2*u3+3*u2)*vb+(u3-u2)*m1
 }
 let active=smooth(t/0.2)*smooth((3.0-t)/0.3),lift=smooth((t-3.02)/0.25)*smooth((3.9-t)/0.25)
 let angle=0.006*sin(t*Double.pi*2/0.72)*active+0.022*lift
 return(value(0),value(1),angle)
}
func displacement(_ x:Double,_ y:Double,_ m:(Double,Double,Double))->Pt {
 let root:Pt=(410,681),end:Pt=(476,625),vx=end.0-root.0,vy=end.1-root.1
 let u=((x-root.0)*vx+(y-root.1)*vy)/(vx*vx+vy*vy)
 let weight=smooth((u-0.10)/0.90),angle=m.2*weight,ca=cos(angle),sa=sin(angle),dx=x-472,dy=y-636
 return(m.0*weight+dx*(ca-1)-dy*sa,m.1*weight+dx*sa+dy*(ca-1))
}
func sourceFrame(_ f:Int)->Raster {
 let t=Double(f%count)/Double(fps),m=motion(t)
 if abs(m.0)+abs(m.1)+abs(m.2)<0.0000001 {return original}
 var p=underlay.pixels
 for y in 537..<710 {for x in 393..<540 {
  var xx=Double(x),yy=Double(y)
  for _ in 0..<5 {let d=displacement(xx,yy,m);xx=Double(x)-d.0;yy=Double(y)-d.1}
  let alpha=sample(foreground,xx,yy,3)/255
  if alpha<0.0001 {continue}
  let i=(y*iw+x)*4
  for c in 0..<3 {let fg=sample(foreground,xx,yy,c);p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1-alpha)+fg)))}
 }}
 return .init(pixels:p,width:iw,height:ih)
}
func resize(_ p:Raster,_ w:Int,_ h:Int)->Raster {
 var out=[UInt8](repeating:0,count:w*h*4)
 for y in 0..<h {for x in 0..<w {
  let xx=(Double(x)+0.5)*Double(p.width)/Double(w)-0.5,yy=(Double(y)+0.5)*Double(p.height)/Double(h)-0.5,i=(y*w+x)*4
  for c in 0..<3 {out[i+c]=UInt8(max(0,min(255,sample(p,max(0,xx),max(0,yy),c))))};out[i+3]=255
 }}
 return .init(pixels:out,width:w,height:h)
}
func preview(_ f:Int)->Raster {resize(sourceFrame(f),768,873)}
func rankOne(_ f:Int)->Raster {
 let local=resize(sourceFrame(f),264,300),w=576,h=1120
 var p=[UInt8](repeating:0,count:w*h*4)
 for k in 0..<w*h {p[k*4+3]=255}
 for y in 0..<300 {for x in 0..<264 {
  let edge=smooth(Double(y)/16)*smooth(Double(263-x)/18)
  for c in 0..<3{p[((y+820)*w+x)*4+c]=UInt8(Double(local.pixels[(y*264+x)*4+c])*edge)}
 }}
 return .init(pixels:p,width:w,height:h)
}
func png(_ p:Raster,_ name:String) {
 let d=CGImageDestinationCreateWithURL(out.appendingPathComponent(name) as CFURL,UTType.png.identifier as CFString,1,nil)!
 CGImageDestinationAddImage(d,image(p),nil);precondition(CGImageDestinationFinalize(d))
}
struct Bin {let r:Int,g:Int,b:Int,count:Int}
func encode(_ name:String,_ render:(Int)->Raster) throws ->Int {
 let first=render(0),w=first.width,h=first.height
 var histogram:[Int:Int]=[:]
 for raster in [first,render(52)] {for k in stride(from:0,to:w*h,by:2) {let i=k*4,key=(Int(raster.pixels[i])>>3)<<10 | (Int(raster.pixels[i+1])>>3)<<5 | Int(raster.pixels[i+2])>>3;histogram[key,default:0]+=1}}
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
 precondition(abs(duration-8)<0.001)
 return gif.count
}
if CommandLine.arguments.contains("--preview") {
 for f in [0,12,28,52,64,72] {png(preview(f),"preview-final-\(f).png")}
 var debug=original
 for k in mask.indices where mask[k] {let i=k*4;debug.pixels[i]=UInt8((Int(debug.pixels[i])+255)/2);debug.pixels[i+1]/=2;debug.pixels[i+2]/=2}
 png(debug,"foreground-mask-check-final.png")
 print("Preview ready");exit(0)
}
var checks:[String:Any]=[:]
precondition(sourceFrame(0).pixels==original.pixels)
precondition(sourceFrame(count).pixels==original.pixels)
var changed=0
for f in [12,28,52,64,72,92,132] {
 let p=sourceFrame(f)
 for k in 0..<iw*ih {
  let i=k*4,delta=(0..<3).reduce(0){$0+abs(Int(p.pixels[i+$1])-Int(original.pixels[i+$1]))}
  if delta>0 {let x=k%iw,y=k/iw;precondition(x>=393 && x<540 && y>=537 && y<710,"Pixels outside right-hand area changed");if f==52 {changed+=1}}
 }
}
precondition(changed>100,"Writing motion must be visible")
let closeBytes=try encode("writing-only-closeup-v1.gif",preview)
let fullBytes=try encode("rank-1-writing-only-v1.gif",rankOne)
checks=["frames":count,"fps":fps,"durationSeconds":8,"loop":true,"firstFrameMatchesApprovedStill":true,"fixedLeftHand":true,"fixedHeadTorsoLegs":true,"fixedBackgroundOutsideHandOcclusion":true,"newPersonPoses":0,"changedSourcePixelsAtLargestStroke":changed,"closeupBytes":closeBytes,"rankOneBytes":fullBytes]
try JSONSerialization.data(withJSONObject:checks,options:[.prettyPrinted,.sortedKeys]).write(to:out.appendingPathComponent("verification.json"))
print("Verified \(changed) moving source pixels, both 160-frame / 8-second GIFs")
