import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("output/concepts/festival-karakuri/stages-v1")
let w=640,h=960,fps=25,n=800
let tau=Double.pi*2
let space=CGColorSpaceCreateDeviceRGB()
let info=CGImageAlphaInfo.premultipliedLast.rawValue
let src=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-5-world-v5-festival.png") as CFURL,nil)!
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
let plate=loadPixels("rank-5-world-v5-cleanplate.png")
let detailPlate=loadPixels("rank-5-world-v5-cleanplate.png")
let kettlePlate=loadPixels("rank-5-world-v5-cleanplate.png")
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
 Sprite(kind:7,x:423,y:719,width:80,height:87,phase:0),
 Sprite(kind:11,x:478,y:783,width:35,height:43,phase:0),
 Sprite(kind:12,x:153,y:1047,width:23,height:41,phase:0.3),
 Sprite(kind:13,x:182,y:1054,width:22,height:45,phase:2.1),
 Sprite(kind:14,x:207,y:1053,width:24,height:40,phase:4.3),
 Sprite(kind:15,x:573,y:1088,width:43,height:60,phase:0.8),
 Sprite(kind:16,x:614,y:1092,width:39,height:60,phase:3.1),
 Sprite(kind:17,x:685,y:1141,width:47,height:48,phase:0),
 Sprite(kind:18,x:708,y:402,width:17,height:34,phase:1.1),
 Sprite(kind:19,x:755,y:402,width:18,height:34,phase:3.6),
 Sprite(kind:20,x:727,y:408,width:23,height:26,phase:0),
 Sprite(kind:21,x:300,y:881,width:54,height:128,phase:1.3),
 Sprite(kind:22,x:553,y:971,width:56,height:116,phase:4.0)
]
func rect(_ x:Double,_ y:Double,_ s:Sprite)->Double {clamp(min(x-s.x,s.x+s.width-x,y-s.y,s.y+s.height-y)/1.4)}
let kettleBody:[Pt]=[(688,1159),(692,1159),(695,1165),(698,1166),(699,1163),(707,1162),(707,1156),(713,1156),(713,1162),(721,1163),(725,1167),(727,1173),(726,1181),(722,1186),(702,1187),(696,1183),(694,1172),(691,1168)]
func kettleMask(_ x:Double,_ y:Double)->Double {
 let ring=abs(hypot((x-710)/13.0,(y-1159)/14.5)-1)
 let handle=clamp((0.14-ring)/0.06)*clamp((1169-y)/3)
 let removed=(0..<3).reduce(0.0){$0+abs(sample(base,x*scale,y*scale,$1)-sample(kettlePlate,x*scale,y*scale,$1))}
 return max(polygon(x,y,kettleBody),handle)*clamp((removed-15)/25)
}
func kettleAngle(_ phase:Double)->Double {
 let pulse=0.68+0.32*sin(phase*3+0.4)
 return 0.052*pulse*(sin(phase*18)+0.29*sin(phase*31+0.7))
}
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
 case 21,22:
  let shape:[Pt]=s.kind==21 ? [(304,887),(340,887),(351,1000),(313,1006)] : [(557,977),(596,978),(606,1081),(564,1084)]
  return polygon(x,y,shape)*clamp((y-s.y-5)/9)
 case 18,19:
  let c=color(x,y)
  return rct*clamp((c[2]-65)/35)*clamp((diff(x,y)-20)/25)
 case 20:
  return rct*clamp((1.0-hypot((x-738)/10.0,(y-421)/11.0))/0.10)*clamp((diff(x,y)-10)/20)
 case 17:return rct*kettleMask(x,y)
 case 15,16:
  let shape:[Pt]=s.kind==15 ? [(576,1090),(615,1095),(614,1145),(578,1139)] : [(617,1095),(649,1099),(650,1149),(617,1144)]
  return polygon(x,y,shape)*clamp((y-(s.kind==15 ? 1090:1095))/6)
 case 11:
  return polygon(x,y,[(480,817),(481,803),(486,791),(496,786),(508,786),(507,791),(502,795),(501,805),(495,816),(486,823)])*clamp((abs(sample(base,x*scale,y*scale,0)-sample(detailPlate,x*scale,y*scale,0))-6)/13)
 case 12,13,14:
  let c=color(x,y)
  let removed=(0..<3).reduce(0.0){$0+abs(sample(base,x*scale,y*scale,$1)-sample(detailPlate,x*scale,y*scale,$1))}
  return rct*clamp((removed-20)/25)*clamp((c[2]-43)/15)
 case 7:
  let outline:[Pt]=[(446,724),(459,732),(466,742),(478,727),(486,734),(487,752),(492,758),(494,767),(488,775),(490,791),(487,803),(455,805),(442,796),(438,783),(425,781),(424,771),(442,768),(443,750),(442,731)]
  return polygon(x,y,outline)*clamp((diff(x,y)-7)/13)*clamp((804-y)/7)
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
  for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double((s.kind==17 ? kettlePlate:(s.kind>=11 ? detailPlate:plate))[i+c])*a)}
 }}
}
// Erase full antialiased backing of both original sticks, never only their centerlines.
for y in Int(764*scale)...Int(805*scale) {for x in Int(280*scale)...Int(338*scale) {
 let a=max(stick(Double(x)/scale,Double(y)/scale,0,5),stick(Double(x)/scale,Double(y)/scale,1,5)),i=(y*w+x)*4
 for c in 0..<3 {clean[i+c]=UInt8(Double(clean[i+c])*(1-a)+Double(plate[i+c])*a)}
}}
let hits:[(Double,Int)]=[(1,0),(1.62,1),(2.18,0),(4.9,1),(5.55,0),(8,0),(8.6,1),(9.16,0),(12,1),(12.6,0),(13.22,1)]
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
 if s.kind==21 || s.kind==22 {
  let u=clamp((y-s.y-7)/(s.height-8)),dx=(5*sin(phase*2+s.phase)+2.1*sin(phase*5+s.phase-u*3))*u*u
  return (x-dx,y-2.2*sin(phase*3+s.phase+u*3)*u*u)
 }
 if s.kind==20 {return rotated(x,y,(738,408),-0.075*sin(phase*2+0.8))}
 if s.kind==17 {return rotated(x,y,(711,1185),-kettleAngle(phase))}
 if s.kind==11 {
  let u=clamp((823-y)/36)
  return rotated(x,y,(481,821),-(0.26*sin(phase*3+0.4)+0.065*sin(phase*5))*u)
 }
 if s.kind==15 || s.kind==16 {
  let u=clamp((y-1095)/53),dx=(4.5*sin(phase*3+s.phase)+1.4*sin(phase*5+s.phase-u*2))*pow(u,1.5)
  let dy=1.5*sin(phase*3+s.phase+u*2)*u*u
  return (x-dx,y-dy)
 }
 if s.kind>=12 {
  let u=clamp((y-s.y)/(s.height-3)),a=(0.18*sin(phase*3+s.phase)+0.055*sin(phase*5+s.phase*1.7))*u
  return rotated(x,y,(s.x+s.width*0.5,s.y),-a)
 }
 if s.kind==2 {return rotated(x,y,(377,598),-0.10*sin(phase*2+0.3))}
 if s.kind==3 {return rotated(x,y,(234,637),-0.085*sin(phase*2))}
 if s.kind==5 {return rotated(x,y,(265,784),-armAngle(t,0))}
 if s.kind==6 {return rotated(x,y,(296,787),-armAngle(t,1))}
 if s.kind==7 {
  // One connected upper body: flute remains at the mouth, waist and feet remain anchored.
  let gain=clamp((804-y)/20),a=0.033*sin(phase*4)*gain
  return rotated(x,y,(469,804),-a)
 }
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
// Local canopy clusters bend independently; the trunks and roof stay in their original pixels.
struct LeafCluster { let x:Double,y:Double,rx:Double,ry:Double,amp:Double,phase:Double,frequency:Double }
let clusters:[LeafCluster]=[
 .init(x:335,y:368,rx:87,ry:39,amp:3.0,phase:0.2,frequency:2),
 .init(x:254,y:397,rx:65,ry:34,amp:3.8,phase:1.6,frequency:3),
 .init(x:411,y:408,rx:78,ry:38,amp:3.6,phase:3.1,frequency:2),
 .init(x:474,y:455,rx:62,ry:39,amp:3.8,phase:4.3,frequency:3),
 .init(x:182,y:465,rx:82,ry:42,amp:3.4,phase:2.5,frequency:2),
 .init(x:124,y:548,rx:76,ry:40,amp:3.5,phase:5.6,frequency:3),
 .init(x:560,y:502,rx:63,ry:36,amp:3.8,phase:1.1,frequency:2),
 .init(x:637,y:529,rx:53,ry:31,amp:4.1,phase:3.6,frequency:3),
 .init(x:702,y:567,rx:52,ry:34,amp:4.3,phase:5.2,frequency:2),
 .init(x:440,y:291,rx:57,ry:29,amp:3.6,phase:3.2,frequency:2),
 .init(x:390,y:317,rx:61,ry:27,amp:3.8,phase:4.9,frequency:3),
 .init(x:500,y:325,rx:60,ry:27,amp:4.1,phase:1.9,frequency:2),
 .init(x:530,y:370,rx:57,ry:26,amp:3.3,phase:2.6,frequency:3),
 .init(x:562,y:415,rx:53,ry:28,amp:3.8,phase:0.7,frequency:2),
 .init(x:845,y:374,rx:59,ry:29,amp:4.1,phase:3.9,frequency:3),
 .init(x:791,y:427,rx:62,ry:30,amp:3.4,phase:5.9,frequency:2),
 .init(x:916,y:425,rx:62,ry:31,amp:4.0,phase:1.3,frequency:3),
 .init(x:934,y:510,rx:53,ry:27,amp:3.4,phase:2.9,frequency:2),
 .init(x:604,y:193,rx:78,ry:30,amp:4.1,phase:4.1,frequency:2),
 .init(x:511,y:224,rx:77,ry:34,amp:3.7,phase:1.1,frequency:3),
 .init(x:442,y:275,rx:83,ry:33,amp:3.8,phase:2.7,frequency:2),
 .init(x:553,y:275,rx:65,ry:29,amp:4.3,phase:5.3,frequency:3),
 .init(x:692,y:250,rx:60,ry:32,amp:4.1,phase:0.6,frequency:2),
 .init(x:804,y:201,rx:77,ry:29,amp:4.0,phase:3.1,frequency:3),
 .init(x:890,y:245,rx:76,ry:31,amp:3.7,phase:5.1,frequency:2),
 .init(x:945,y:302,rx:58,ry:30,amp:4.0,phase:2.1,frequency:3)
]
struct LeafWarp {let x:Int,y:Int,dx:Double,dy:Double,weight:Double}
// Precompute influence weights rather than changing the entire tree silhouette as a single rubber sheet.
var leafPixels:[(Int,Int,[(Int,Double)])]=[]
for y in Int(150*scale)...Int(620*scale) {for x in Int(40*scale)...Int(993*scale) {
 let px=Double(x)/scale,py=Double(y)/scale
 if fixedArchitecture(px,py){continue}
 // Lantern strings remain attached; leaf deformation must not smear the new festival decorations.
 let protectedLights:[Pt]=[(622,330),(677,326),(734,308),(781,296),(415,460),(461,460),(511,441),(831,603),(911,577)]
 if protectedLights.contains(where:{hypot((px-$0.0)/25,(py-$0.1)/30)<1.1}) {continue}
 let strings:[(Pt,Pt)]=[((569,287),(621,307)),((621,307),(678,307)),((678,307),(734,290)),((734,290),(785,267)),((354,413),(409,432)),((409,432),(468,431)),((468,431),(512,418)),((512,418),(570,386)),((745,566),(831,580)),((831,580),(909,551)),((909,551),(944,528))]
 if strings.contains(where:{capsule(px,py,$0.0,$0.1,4)>0}) {continue}
 // New rear trees grew through former canopy space: keep their bark and forked branches rigid.
 let trunks:[(Pt,Pt,Double)]=[((477,535),(482,405),11),((482,416),(454,345),5),((483,416),(529,371),4),((887,541),(873,416),9),((875,457),(820,421),4),((877,461),(927,423),4)]
 if trunks.contains(where:{capsule(px,py,$0.0,$0.1,$0.2)>0}){continue}
 let oldTrees:[(Pt,Pt,Double)]=[((552,472),(576,309),18),((573,333),(510,261),9),((578,313),(650,259),8),((886,459),(858,302),16),((860,328),(787,270),8),((867,318),(936,263),7)]
 if oldTrees.contains(where:{capsule(px,py,$0.0,$0.1,$0.2)>0}){continue}
 var influences:[(Int,Double)]=[]
 for (j,c) in clusters.enumerated() {
  let rr=pow((px-c.x)/c.rx,2)+pow((py-c.y)/c.ry,2)
  if rr<1 {influences.append((j,pow(1-rr,2)))}
 }
 if !influences.isEmpty{leafPixels.append((x,y,influences))}
}}
func animateFoliage(_ p:inout [UInt8],_ phase:Double) {
 let shifts=clusters.map{c in (c.amp*(sin(phase*c.frequency+c.phase)+0.24*sin(phase*(c.frequency+2)+c.phase*1.4)),0.7*sin(phase*(c.frequency+1)+c.phase))}
 for (x,y,influences) in leafPixels {
  var dx=0.0,dy=0.0
  for (j,a) in influences {dx += shifts[j].0*a;dy += shifts[j].1*a}
  let i=(y*w+x)*4
  for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,sample(base,Double(x)-dx*scale,Double(y)-dy*scale,c))))}
 }
}
struct Lamp {let x:Double,y:Double,rx:Double,ry:Double,phase:Double}
let lamps:[Lamp]=[
 .init(x:238,y:674,rx:35,ry:35,phase:0.3),
 .init(x:300,y:1128,rx:34,ry:34,phase:2.0),
 .init(x:665,y:736,rx:26,ry:28,phase:4.2),
 .init(x:909,y:659,rx:21,ry:25,phase:5.4),
 .init(x:806,y:716,rx:22,ry:27,phase:1.2),
 .init(x:691,y:1129,rx:40,ry:42,phase:3.5),
 .init(x:742,y:445,rx:35,ry:33,phase:0.9),
 .init(x:588,y:522,rx:24,ry:31,phase:4.5),
 .init(x:746,y:577,rx:25,ry:30,phase:2.7),
 .init(x:622,y:330,rx:20,ry:24,phase:1.4),
 .init(x:677,y:326,rx:20,ry:25,phase:3.9),
 .init(x:734,y:308,rx:20,ry:25,phase:5.6),
 .init(x:781,y:296,rx:20,ry:25,phase:0.2),
 .init(x:415,y:460,rx:23,ry:26,phase:2.1),
 .init(x:461,y:460,rx:23,ry:26,phase:4.7),
 .init(x:511,y:441,rx:23,ry:26,phase:1.0),
 .init(x:831,y:603,rx:20,ry:25,phase:3.2),
 .init(x:911,y:577,rx:20,ry:25,phase:5.9),
 .init(x:834,y:1120,rx:20,ry:25,phase:0.7)
]
func brightness(_ phase:Double,_ seed:Double)->Double {
 // A continuous, periodic but irregular blend: independent lamps, no synchronised strobe or blackouts.
 let wave=0.5+0.25*sin(phase*3+seed)+0.15*sin(phase*7+seed*2.8)+0.10*sin(phase*13+seed*4.1)
 let dip=pow(max(0,sin(phase*5+seed*3.7)),12)
 return 0.64+0.36*wave-0.12*dip
}
func animateLights(_ p:inout [UInt8],_ phase:Double) {
 for lamp in lamps {
  let value=brightness(phase,lamp.phase)
  for y in max(0,Int((lamp.y-lamp.ry*2.5)*scale))...min(h-1,Int((lamp.y+lamp.ry*2.5)*scale)) {
   for x in max(0,Int((lamp.x-lamp.rx*2.5)*scale))...min(w-1,Int((lamp.x+lamp.rx*2.5)*scale)) {
    let px=Double(x)/scale,py=Double(y)/scale,i=(y*w+x)*4
    let rr=pow((px-lamp.x)/lamp.rx,2)+pow((py-lamp.y)/lamp.ry,2)
    let r=Double(p[i]),g=Double(p[i+1]),b=Double(p[i+2])
    let warm=clamp((r-b-15)/55)*clamp((g-b-5)/30)
    let mask=exp(-rr*1.25)*warm
    let gain=1+(value-1)*mask
    for c in 0..<3 {p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*gain)))}
   }
  }
 }
}
// Continuous wisps emerge from the kettle spout, curl upward and fade without popping.
func animateSteam(_ p:inout [UInt8],_ phase:Double) {
 let mouth=rotated(690,1160,(711,1185),kettleAngle(phase))
 // Connected, visibly curling ribbons of vapor; motion travels upward rather than blinking dots.
 for strand in 0..<3 {
  let offset=Double(strand)*1.8
  for step in 0..<135 {
   let u=Double(step)/134
   let cx=(mouth.0-4*u+11*u*sin(phase*3-u*7+offset)+4*u*sin(phase*5-u*11+offset))*scale
   let cy=(mouth.1-u*89)*scale
   let width=(1.0+2.5*u)*scale
   let pulse=0.7+0.3*sin(phase*4-u*12+offset)
   let opacity=0.073*pow(1-u,1.15)*pulse
   let radius=max(2,Int(ceil(width*2.7)))
   for y in max(0,Int(cy)-radius)...min(h-1,Int(cy)+radius) {for x in max(0,Int(cx)-radius)...min(w-1,Int(cx)+radius) {
    let rr=(pow(Double(x)-cx,2)+pow(Double(y)-cy,2))/(width*width)
    if rr<7 {blend(&p,x,y,[231,220,198],opacity*exp(-rr*0.65))}
   }}
  }
 }
}
// Five costumes / six poses, reused across fifteen independent little encounters.
struct AtlasPixels {let width:Int,height:Int; let pixels:[UInt8]}
func loadAtlas()->AtlasPixels {
 let source=CGImageSourceCreateWithURL(folder.appendingPathComponent("rank-5-fox-residents-atlas-v1.png") as CFURL,nil)!
 let im=CGImageSourceCreateImageAtIndex(source,0,nil)!
 var p=[UInt8](repeating:0,count:im.width*im.height*4)
 p.withUnsafeMutableBytes{b in
  let c=CGContext(data:b.baseAddress,width:im.width,height:im.height,bitsPerComponent:8,bytesPerRow:im.width*4,space:space,bitmapInfo:info)!
  c.draw(im,in:CGRect(x:0,y:0,width:im.width,height:im.height))
 }
 return AtlasPixels(width:im.width,height:im.height,pixels:p)
}
let atlas=loadAtlas(),cellW=atlas.width/6,cellH=atlas.height/5
precondition(atlas.width%6==0 && atlas.height%5==0)
if CommandLine.arguments.contains("--atlas-info") {
 for (x,y) in [(120,145),(124,61),(108,80),(110,190),(100,150)] {
  let i=(y*atlas.width+x)*4;print(x,y,Array(atlas.pixels[i..<(i+4)]))
 }
 exit(0)
}
struct CellBounds {let top:Double,bottom:Double}
var cells:[CellBounds]=[]
for row in 0..<5 {for col in 0..<6 {
 var top=cellH,bottom=0
 for y in 15..<(cellH-1) {for x in Int(Double(cellW)*0.23)..<Int(Double(cellW)*0.85) {
  let i=((row*cellH+y)*atlas.width+col*cellW+x)*4
  if atlas.pixels[i+3]>128 {top=min(top,y);bottom=max(bottom,y)}
 }}
 precondition(bottom>top)
 cells.append(CellBounds(top:Double(top),bottom:Double(bottom)))
}}
func atlasSample(_ x:Double,_ y:Double,_ channel:Int)->Double {
 let xx=max(0,min(Double(atlas.width-2),x)),yy=max(0,min(Double(atlas.height-2),y)),ix=Int(xx),iy=Int(yy)
 let fx=xx-Double(ix),fy=yy-Double(iy),i=(iy*atlas.width+ix)*4+channel
 return Double(atlas.pixels[i])*(1-fx)*(1-fy)+Double(atlas.pixels[i+4])*fx*(1-fy)+Double(atlas.pixels[i+atlas.width*4])*(1-fx)*fy+Double(atlas.pixels[i+atlas.width*4+4])*fx*fy
}
struct Visit {let id:Int,start:Double,duration:Double,row:Int,height:Double,mode:Int,pair:Bool,points:[Pt],label:String}
let visits:[Visit]=[
 .init(id:1,start:0,duration:7,row:0,height:116,mode:0,pair:false,points:[(332,1240),(425,1240),(528,1240)],label:"手前の広場を横切る"),
 .init(id:2,start:2,duration:6,row:1,height:110,mode:0,pair:false,points:[(527,1194),(453,1192),(360,1191)],label:"参道の入口を行き交う"),
 .init(id:3,start:4,duration:6,row:2,height:94,mode:4,pair:false,points:[(510,895),(552,891),(608,880)],label:"囃子堂前の広場を散歩"),
 .init(id:4,start:6,duration:7,row:3,height:112,mode:2,pair:false,points:[(452,1227),(503,1227),(534,1224)],label:"茶屋の手前で一息"),
 .init(id:5,start:8,duration:6,row:4,height:112,mode:2,pair:false,points:[(348,1220),(302,1220)],label:"狐面の屋台を眺める"),
 .init(id:6,start:10,duration:7,row:1,height:110,mode:1,pair:true,points:[(352,1238),(389,1240)],label:"広場で立ち話"),
 .init(id:7,start:12,duration:6,row:0,height:94,mode:2,pair:false,points:[(533,890),(581,882)],label:"囃子堂の前で耳を傾ける"),
 .init(id:8,start:14,duration:5,row:2,height:75,mode:0,pair:false,points:[(707,504),(731,504)],label:"社の前の踊り場を歩く"),
 .init(id:9,start:16,duration:6,row:4,height:84,mode:5,pair:false,points:[(643,972),(694,959),(742,970),(791,1005)],label:"橋を渡る"),
 .init(id:10,start:18,duration:7,row:3,height:75,mode:3,pair:false,points:[(771,500),(748,500)],label:"社の前で会釈"),
 .init(id:11,start:20,duration:6,row:1,height:112,mode:0,pair:false,points:[(529,1232),(475,1232),(406,1232)],label:"屋台の並ぶ広場を帰る"),
 .init(id:12,start:22,duration:6,row:0,height:110,mode:2,pair:false,points:[(746,1240),(800,1236)],label:"団子の屋台に寄る"),
 .init(id:13,start:24,duration:7,row:2,height:96,mode:1,pair:true,points:[(528,885),(578,885)],label:"囃子を聞きながら立ち話"),
 .init(id:14,start:26,duration:6,row:4,height:112,mode:4,pair:false,points:[(621,1242),(566,1242),(524,1242)],label:"茶屋から広場に戻る"),
 .init(id:15,start:28,duration:6,row:3,height:106,mode:2,pair:false,points:[(382,1173),(438,1173)],label:"参道の入口で祭りを見渡す")
]
precondition(visits.count==15)
let groundZones:[[Pt]]=[
 [(286,1175),(535,1153),(551,1210),(651,1220),(823,1215),(827,1252),(514,1283),(306,1262)],
 [(492,852),(604,829),(699,862),(660,916),(509,924),(481,892)],
 [(694,486),(791,486),(790,521),(690,523)]
]
func onGround(_ p:Pt)->Bool {groundZones.contains{polygon(p.0,p.1,$0)>0.5}}
for visit in visits where visit.id != 9 {
 for j in 0..<visit.points.count {
  precondition(onGround(visit.points[j]),"Route endpoint outside paved ground: \(visit.id)")
  if visit.pair {precondition(onGround((visit.points[j].0+49,visit.points[j].1+3)),"Talk partner outside paved ground")}
 }
}
func routePoint(_ points:[Pt],_ progress:Double)->(Pt,Double) {
 let lengths=(0..<(points.count-1)).map{hypot(points[$0+1].0-points[$0].0,points[$0+1].1-points[$0].1)}
 let total=lengths.reduce(0,+);var d=clamp(progress)*total
 for j in lengths.indices {
  if d<=lengths[j] || j==lengths.count-1 {
   let u=clamp(d/lengths[j]),a=points[j],b=points[j+1]
   return ((a.0+(b.0-a.0)*u,a.1+(b.1-a.1)*u),b.0-a.0)
  }
  d -= lengths[j]
 }
 return (points.last!,1)
}
for visit in visits where visit.id != 9 {
 for step in 0...100 {
  let (point,_)=routePoint(visit.points,Double(step)/100)
  precondition(onGround(point),"Walk crossed outside paving")
  if visit.pair {precondition(onGround((point.0+49,point.1+3)),"Pair crossed outside paving")}
 }
}
func frontBridgeRail(_ x:Double,_ y:Double)->Double {
 let rail:[Pt]=[(620,953),(643,943),(668,937),(694,936),(716,939),(743,946),(766,956),(790,970),(791,978),(771,966),(743,953),(716,946),(695,943),(670,945),(644,952),(622,964)]
 let rim:[Pt]=[(623,983),(644,977),(667,970),(694,968),(716,974),(741,983),(768,1002),(791,1021),(791,1034),(765,1012),(741,995),(713,984),(694,981),(667,981),(645,988),(624,997)]
 return max(polygon(x,y,rail),polygon(x,y,rim),capsule(x,y,(618,940),(618,1005),6),capsule(x,y,(694,940),(694,976),3.8),capsule(x,y,(743,950),(743,996),3.5),capsule(x,y,(790,960),(790,1034),6.0))
}
struct Guest {let row:Int,col:Int,point:Pt,height:Double,opacity:Double,flip:Bool,lean:Double,bridge:Bool}
func drawGuest(_ p:inout [UInt8],_ guest:Guest) {
 let bounds=cells[guest.row*6+guest.col],z=guest.height/(bounds.bottom-bounds.top),center=Double(cellW)*0.5
 let foot=guest.point,margin=guest.height*0.72
 // A small grounded contact shadow travels with the feet.
 for y in max(0,Int((foot.1-1.5)*scale))...min(h-1,Int((foot.1+2)*scale)) {for x in max(0,Int((foot.0-guest.height*0.15)*scale))...min(w-1,Int((foot.0+guest.height*0.15)*scale)) {
  let d=pow((Double(x)/scale-foot.0)/(guest.height*0.16),2)+pow((Double(y)/scale-foot.1)/1.8,2)
  blend(&p,x,y,[18,17,22],guest.opacity*0.18*exp(-d*1.8))
 }}
 for y in max(0,Int((foot.1-guest.height-4)*scale))...min(h-1,Int((foot.1+3)*scale)) {for x in max(0,Int((foot.0-margin)*scale))...min(w-1,Int((foot.0+margin)*scale)) {
  let px=Double(x)/scale,py=Double(y)/scale
  if guest.bridge && frontBridgeRail(px,py)>0.1 {continue}
  let q=rotated(px,py,foot,-guest.lean)
  var sx=(q.0-foot.0)/z+center
  let sy=(q.1-foot.1)/z+bounds.bottom
  if guest.flip{sx=Double(cellW)-sx}
  if sx<0 || sx>=Double(cellW-1) || sy<15 || sy>=Double(cellH-1){continue}
  let ax=Double(guest.col*cellW)+sx,ay=Double(guest.row*cellH)+sy
  let a=atlasSample(ax,ay,3)/255
  if a<0.035{continue}
  let opacity=a*guest.opacity,i=(y*w+x)*4
  for c in 0..<3 {
   let rgb=atlasSample(ax,ay,c)/a
   p[i+c]=UInt8(max(0,min(255,Double(p[i+c])*(1-opacity)+rgb*opacity)))
  }
 }}
}
func animateResidents(_ p:inout [UInt8],_ seconds:Double) {
 var guests:[Guest]=[]
 for visit in visits {
  let elapsed=(seconds-visit.start+32).truncatingRemainder(dividingBy:32)
  if elapsed>=visit.duration{continue}
  let u=elapsed/visit.duration
  let stop=visit.mode==1 ? 0.30 : (visit.mode==2 ? 0.35 : (visit.mode==3 ? 0.43:1.0))
  let progress=min(1,u/stop),walking=progress<0.999
  let (point,direction)=routePoint(visit.points,progress)
  let opacity=ease(elapsed/0.75)*ease((visit.duration-elapsed)/0.9)
  let length=(0..<(visit.points.count-1)).reduce(0.0){$0+hypot(visit.points[$1+1].0-visit.points[$1].0,visit.points[$1+1].1-visit.points[$1].1)}
  // Gait advances with distance, so short slow walks do not pedal rapidly in place.
  let gait=length*progress/(visit.height*0.13)
  let col=walking ? (Int(gait)+visit.row)%4 : (visit.mode==1 ? 4+Int(elapsed*1.4)%2:4)
  let lean=walking ? 0.006*sin(elapsed*9): (visit.mode==3 ? 0.12*pow(max(0,sin((u-stop)/(1-stop)*Double.pi)),2) : 0.008*sin(elapsed*2))
  guests.append(Guest(row:visit.row,col:col,point:point,height:visit.height,opacity:opacity,flip:(!walking && visit.id==7) || direction<0,lean:lean,bridge:visit.id==9))
  if visit.pair {
   let other=(point.0+49,point.1+3)
   guests.append(Guest(row:(visit.row+2)%5,col:walking ? (Int(gait)+1)%4 : 4+Int(elapsed*1.2+0.8)%2,point:other,height:visit.height*0.98,opacity:opacity,flip:walking ? direction<0:true,lean:-0.012*sin(elapsed*2+0.7),bridge:false))
  }
 }
 precondition(guests.count<=6,"Keep the neighborhood quiet")
 for guest in guests.sorted(by:{$0.point.1<$1.point.1}){drawGuest(&p,guest)}
}

func frame(_ input:Int)->[UInt8] {
 let f=input==n-1 ? 0:input,t=Double(f%400)/Double(fps),phase=tau*Double(f)/400
 var p=clean
 animateFoliage(&p,phase)
 let ordered=sprites.filter{$0.kind>=11}+sprites.filter{$0.kind<9 && $0.kind != 5 && $0.kind != 6}+[sprites[6],sprites[5]]
 for s in ordered {
  let margin=(s.kind==5 || s.kind==6) ? 45.0:36.0
  let xmin=max(0,Int((s.x-margin)*scale)),xmax=min(w-1,Int((s.x+s.width+margin)*scale))
  let ymin=max(0,Int((s.y-margin)*scale)),ymax=min(h-1,Int((s.y+s.height+margin)*scale))
  for y in ymin...ymax {for x in xmin...xmax {
   let px=Double(x)/scale,py=Double(y)/scale
   if (s.kind==9 || s.kind==10) && fixedArchitecture(px,py){continue}
   let (sx,sy)=inverse(px,py,s,phase,t),a=alpha(sx,sy,s)
   if a>0 {
    let i=(y*w+x)*4
    let light=1.0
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
 animateLights(&p,phase)
 animateSteam(&p,phase)
 animateResidents(&p,Double(f)/Double(fps))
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
if CommandLine.arguments.contains("--preview") {
 for f in [0,75,250,400,575,675,750] {
  let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-5-v2-preview-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
  CGImageDestinationAddImage(dest,image(frame(f)),nil);precondition(CGImageDestinationFinalize(dest))
 }
 print("Rank5 preview frames rendered")
 exit(0)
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
let out=folder.appendingPathComponent("rank-5-animation-v2-festival.gif")
try gif.write(to:out)
let check=CGImageSourceCreateWithURL(out as CFURL,nil)!
precondition(CGImageSourceGetCount(check)==n)

var duration=0.0
for f in 0..<n {
 let props=CGImageSourceCopyPropertiesAtIndex(check,f,nil)! as NSDictionary
 let g=props[kCGImagePropertyGIFDictionary] as! NSDictionary
 duration += (g[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (g[kCGImagePropertyGIFDelayTime] as! Double)
}
precondition(abs(duration-32)<0.001)
precondition(CGImageSourceCreateImageAtIndex(check,n-1,nil) != nil)
for f in [0,25,41,75,105,180,250,360,450,550,650,750] {
 let dest=CGImageDestinationCreateWithURL(folder.appendingPathComponent("rank-5-v2-motion-check-\(f).png") as CFURL,UTType.png.identifier as CFString,1,nil)!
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
