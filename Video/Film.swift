// Offscreen animation. Layout geometry comes from the app module.
import AppKit
@testable import Rectangle

let lang = CommandLine.arguments[1]
let out = URL(fileURLWithPath: "build/Film")
func tr(_ pt: String, _ en: String) -> String { lang == "en" ? en : pt }
typealias F = CGFloat
typealias R = CGRect
typealias P = CGPoint
let pixels = 1440
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let fmt = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
func canvas(_ width: Int, _ height: Int) -> CGContext {
    let c = CGContext(data:nil, width:width,height:height,bitsPerComponent:8,bytesPerRow:4*width,space:cs,bitmapInfo:fmt)!
    c.translateBy(x:0,y:F(height))
    c.scaleBy(x:1,y:-1)
    c.interpolationQuality = .medium
    return c
}
var g = canvas(pixels,pixels)
func use(_ context: CGContext) {
    g = context
    NSGraphicsContext.current = NSGraphicsContext(cgContext:g,flipped:true)
}
func cache(_ w:Int,_ h:Int,_ draw:()->Void) -> CGImage {
    let last = g
    use(canvas(w*2,h*2))
    g.scaleBy(x:2,y:2)
    draw()
    let image = g.makeImage()!
    use(last)
    return image
}
func mix(_ a:F,_ b:F,_ p:F) -> F { a+(b-a)*p }
func blend(_ a:P,_ b:P,_ p:F,_ arc:F=0) -> P {
    P(x:mix(a.x,b.x,p),y:mix(a.y,b.y,p)+4*p*(1-p)*arc)
}
func curve(_ a:R,_ b:R,_ p:F) -> R {
    R(x:mix(a.minX,b.minX,p),y:mix(a.minY,b.minY,p),width:mix(a.width,b.width,p),height:mix(a.height,b.height,p))
}
func ease(_ x:F) -> F { let t=max(0,min(x,1)); return t*t*t*(10+t*(6*t-15)) }
func phase(_ t:F,_ a:F,_ b:F) -> F { ease((t-a)/(b-a)) }
func pulse(_ t:F,_ center:F,_ spread:F) -> F { exp(-pow((t-center)/spread,2)) }
func rgb(_ n:Int,_ alpha:F=1) -> CGColor {
    CGColor(colorSpace:cs, components:[F(n>>16)/255,F((n>>8)&255)/255,F(n&255)/255,alpha])!
}
func fill(_ p:CGPath,_ color:CGColor){g.addPath(p);g.setFillColor(color);g.fillPath()}
func line(_ p:CGPath,_ color:CGColor,_ width:F=1){
    g.addPath(p);g.setStrokeColor(color);g.setLineWidth(width)
    g.setLineJoin(.round);g.setLineCap(.round);g.strokePath()
}
func round(_ r:R,_ radius:F)->CGPath { GlassSurface.round(r,radius:radius) }
func box(_ r:R,_ rad:F,_ c:CGColor){fill(round(r,rad),c)}
func dot(_ x:F,_ y:F,_ radius:F,_ c:CGColor) {
    g.setFillColor(c);g.fillEllipse(in:R(x:x-radius,y:y-radius,width:2*radius,height:2*radius))
}
func shadow(_ offset:F,_ blur:F,_ color:CGColor){
    g.setShadow(offset:CGSize(width:0,height:-offset),blur:blur*g.ctm.a,color:color)
}
func withState(_ draw:()->Void){g.saveGState();draw();g.restoreGState()}
func clip(_ p:CGPath){g.addPath(p);g.clip()}
func gradient(_ colors:[CGColor],_ a:P,_ b:P) {
    let grad = CGGradient(colorsSpace:cs,colors:colors as CFArray,locations:nil)!
    g.drawLinearGradient(grad,start:a,end:b,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
}
func glow(_ x:F,_ y:F,_ radius:F,_ n:Int,_ alpha:F){
    let c=P(x:x,y:y)
    let grad=CGGradient(colorsSpace:cs,colors:[rgb(n,alpha),rgb(n,alpha*0.6),rgb(n,0)] as CFArray,locations:nil)!
    g.drawRadialGradient(grad,startCenter:c,startRadius:0,endCenter:c,endRadius:radius,options:[])
}
func label(_ text:String,_ x:F,_ y:F,_ size:F,_ color:Int,_ weight:NSFont.Weight = .regular,
           align:F=0,face:String?=nil,space:F=0,alpha:F=1){
    let font=face.flatMap{ NSFont(name:$0,size:size) } ?? NSFont.systemFont(ofSize:size,weight:weight)
    let attrs:[NSAttributedString.Key:Any]=[.font:font,.foregroundColor:NSColor(cgColor:rgb(color,alpha))!,.kern:space]
    let w = align == 0 ? 0 : (text as NSString).size(withAttributes:attrs).width
    (text as NSString).draw(at:P(x:x-w*align,y:y),withAttributes:attrs)
}
func img(_ image:CGImage,_ r:R){
    withState {
        g.translateBy(x:r.minX,y:r.maxY);g.scaleBy(x:1,y:-1)
        g.draw(image,in:R(origin:.zero,size:r.size))
    }
}
func icon(_ path:String)->CGImage{
    let image=NSWorkspace.shared.icon(forFile:path)
    var r=R(x:0,y:0,width:256,height:256)
    return image.cgImage(forProposedRect:&r,context:nil,hints:nil)!
}
func glyph(_ name:String,_ x:F,_ y:F,_ width:F,_ ink:Int=0xffffff,_ opacity:F=1) {
    guard let pic = symbols[name] else { return }
    let h=width*F(pic.height)/F(pic.width)
    withState{
        g.translateBy(x:x-width/2,y:y+h/2);g.scaleBy(x:1,y:-1)
        let r=R(x:0,y:0,width:width,height:h)
        g.clip(to:r,mask:pic);g.setFillColor(rgb(ink,opacity));g.fill(r)
    }
}
let symbols:[String:CGImage]=Dictionary(uniqueKeysWithValues:
    ["apple.logo","wifi","battery.100","magnifyingglass","switch.2","sidebar.left",
     "square.and.arrow.up","ellipsis.circle","plus","checkmark","location.fill","square.and.pencil",
     "sun.max.fill","cloud.sun.fill","sunset.fill","moon.stars.fill","line.3.horizontal","minus.magnifyingglass","plus.magnifyingglass"].compactMap { name in
        let config=NSImage.SymbolConfiguration(pointSize:56,weight:.medium)
        guard let symbol=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(config),
              let bitmap=symbol.cgImage(forProposedRect:nil,context:nil,hints:nil) else{return nil}
        return (name,bitmap)
    })
let icons = ["/System/Library/CoreServices/Finder.app","/Applications/Safari.app","/System/Applications/Messages.app",
             "/System/Applications/Preview.app","/System/Applications/Notes.app","/System/Applications/Weather.app",
             "/System/Applications/Music.app","/System/Applications/System Settings.app",FileManager.default.fileExists(atPath:"/Applications/Windows.app/Contents/Resources/AppIcon.icns")
             ? "/Applications/Windows.app" : URL(fileURLWithPath:".build/Tests/Build/Products/Debug/Windows.app").path].map(icon)
let poster = NSImage(contentsOf:out.appendingPathComponent("madeira.png"))!.cgImage(forProposedRect:nil,context:nil,hints:nil)!
let display = R(x:0,y:0,width:1440,height:930)
use(g)
let wallpaper = cache(1440,930){
    gradient([rgb(0x4264ba),rgb(0x9cc6ff),rgb(0xf7c4ad),rgb(0xff7663)],P(x:900,y:-65),P(x:450,y:875))
    glow(1243,284,700,0xffd7ab,0.9)
    glow(380,150,600,0xa2eaff,0.84)
    // Curved folds of light across the desktop.
    func ribbon(_ start:P,_ c1:P,_ c2:P,_ end:P,_ from:P,_ to:P,_ colors:[Int],_ opacity:F=1){
        let p=CGMutablePath();p.move(to:start);p.addCurve(to:end,control1:c1,control2:c2)
        p.addLine(to:P(x:1470,y:960));p.addLine(to:P(x:-10,y:960));p.closeSubpath()
        withState{
            shadow(0,70,rgb(0x302571,0.25));fill(p,rgb(colors.first!,0.15))
        }
        withState {
            clip(p);g.setAlpha(opacity)
            gradient(colors.map{rgb($0)},from,to)
            line(p,rgb(0xffffff,0.48),2.2)
        }
    }
    ribbon(P(x:-20,y:175),P(x:490,y:725),P(x:956,y:0),P(x:1460,y:185),P(x:610,y:175),P(x:385,y:720),
           [0xffebc6,0xffbd8e,0xff8375,0xb54577])
    ribbon(P(x:-20,y:366),P(x:480,y:1048),P(x:820,y:80),P(x:1460,y:286),P(x:740,y:215),P(x:688,y:849),
           [0xfff0bc,0xff9876,0xf84d64,0x952d78])
    ribbon(P(x:-20,y:243),P(x:360,y:789),P(x:753,y:955),P(x:1460,y:345),P(x:61,y:314),P(x:330,y:977),
           [0xffd9ad,0xff9276,0xcb5b91,0x6239a1])
    ribbon(P(x:-20,y:465),P(x:547,y:1284),P(x:858,y:250),P(x:1460,y:458),P(x:871,y:423),P(x:888,y:927),
           [0xffb0ba,0x956fe8,0x4759d7,0x20349c])
    ribbon(P(x:-20,y:704),P(x:505,y:1000),P(x:954,y:249),P(x:1460,y:634),P(x:869,y:523),P(x:991,y:920),
           [0x9ed2ff,0x427dfd,0x3142be,0x1e247a])
    glow(240,897,601,0x40219c,0.62)
    glow(0,15,270,0x1a4289,0.26)
    glow(1440,15,440,0x263b82,0.32)
}
let menu = cache(1440,34) {
    gradient([rgb(0x0a1e58,0.28),rgb(0x172b60,0.14)],.zero,P(x:0,y:34))
    glyph("apple.logo",28,16,17)
    label("Finder",58,8,14,0xffffff,.bold)
    label(tr("Arquivo     Editar     Visualizar     Ir     Janela     Ajuda","File      Edit      View      Go      Window      Help"),130,8,14,0xffffff,.medium)
    glyph("battery.100",1158,17,28);glyph("wifi",1198,17,21)
    glyph("magnifyingglass",1232,17,17);glyph("switch.2",1267,17,18)
    label(tr("Sáb.  12 abr.   10:24","Sat  Apr 12   10:24"),1419,8,14,0xffffff,.semibold,align:1)
    let notch=R(x:635,y:-17,width:170,height:52)
    box(notch,10,rgb(0x0c0c10));dot(720,14,4,rgb(0x171920));dot(720,14,2,rgb(0x161f32))
}

func lights(_ y:F=23) {
    for (i,c) in [0xff5d57,0xffbc31,0x29c642].enumerated() {
        let x=F(i)*21+22
        dot(x,y,7,rgb(0,0.11));dot(x,y,6.3,rgb(c))
    }
}
func picture(_ w:F,_ h:F){
    box(R(x:0,y:0,width:w,height:h),0,rgb(0xf9f9fb))
    lights()
    glyph("sidebar.left",104,23,21,0x4f5461)
    label("Madeira.jpg",w/2,13,16,0x313647,.semibold,align:0.5)
    glyph("minus.magnifyingglass",w-126,23,20,0x50505e)
    glyph("plus.magnifyingglass",w-91,23,20,0x50505e)
    glyph("square.and.arrow.up",w-43,22,20,0x50505e)
    withState {
        g.clip(to:R(x:0,y:46,width:w,height:h-46))
        let ratio=F(poster.width)/F(poster.height)
        let imageW=max(w,(h-46)*ratio),imageH=imageW/ratio
        img(poster,R(x:(w-imageW)*0.5,y:46+(h-46-imageH)*0.28,width:imageW,height:imageH))
        gradient([rgb(0x15436b,0.29),rgb(0x145073,0)],P(x:0,y:45),P(x:0,y:202))
        let size=min(0.138*w,0.204*(h-46))
        label("Madeira",w/2,46+(h-46)*0.063,size,0xffffff,align:0.5,face:"Georgia",space: -0.05*size)
        label("PORTUGAL",w/2+3,46+(h-46)*0.064+size*1.21,0.155*size,0xffffff,.semibold,align:0.5,space:0.068*size)
    }
}
func notes(_ w:F,_ h:F){
    gradient([rgb(0x2d2c30),rgb(0x1c1c1e)],.zero,P(x:0,y:h))
    lights()
    glyph("square.and.pencil",w-63,22,19,0xffcc4e)
    glyph("ellipsis.circle",w-27,23,21,0xffcc4e)
    label(tr("Notas","Notes"),w/2,13,15,0xb9b9be,.medium,align:0.5)
    label(tr("Fim de semana","Weekend plans"),28,63,31,0xffffff,.bold,space:-0.8)
    let pt = ["Reservar a pousada","Conferir a previsão","Caminhar até o mirante","Fotografar o pôr do sol","Jantar no Funchal"]
    let en = ["Book a guesthouse","Check the forecast","Hike to the lookout","Photograph the sunset","Dinner in Funchal"]
    for (i,task) in (lang=="en" ? en : pt).enumerated() {
        let y = 132 + F(i)*min(34,(h-158)/4)
        let done = i<2
        dot(40,y,10,rgb(done ? 0xffc53b : 0x85858c))
        if done {glyph("checkmark",40,y,13,0x221d13)}
        else {dot(40,y,8.4,rgb(0x242427))}
        label(task,62,y-12,19,done ? 0xb3b2b8 : 0xf6f6f6)
    }
}
func weather(_ w:F,_ h:F){
    gradient([rgb(0x1350a0),rgb(0x358beb),rgb(0x91c6f4)],P(x:0,y:0),P(x:w*0.35,y:h))
    glow(w-75,80,220,0xabe2ff,0.5)
    let sy = min(103,h*0.51)
    glow(w-81,sy,89,0xffefbc,0.66)
    dot(w-81,sy,36,rgb(0xfff4bb))
    withState{
        clip(round(R(x:w-117,y:sy-36,width:72,height:72),36))
        gradient([rgb(0xfffdeb),rgb(0xffc23e)],P(x:0,y:sy-38),P(x:0,y:sy+36))
    }
    lights()
    label(tr("Tempo","Weather"),w/2,13,15,0xffffff,.semibold,align:0.5)
    glyph("line.3.horizontal",w-31,23,20)
    label("Funchal",25,53,25,0xffffff,.medium)
    glyph("location.fill",132,68,16)
    label("24°",22,78,55+14*phase(h,240,308),0xffffff,.light,space:-3.3)
    label(tr("Ensolarado","Sunny"),27,158-21*(1-phase(h,240,308)),17,0xffffff,.medium,alpha:phase(h,181,201))
    let top:F=199
    if h<200 {return}
    let compact=1-phase(h,240,308)
    g.translateBy(x:0,y:-36*compact)
    g.translateBy(x:0,y:top)
    g.scaleBy(x:1,y:1-0.27*compact)
    g.translateBy(x:0,y:-top)
    box(R(x:19,y:top,width:w-38,height:97),18,rgb(0x125ba8,0.28))
    let temps = [24,24,25,25,24,23]
    for i in 0..<6 {
        let x=19+(F(i)+0.5)*(w-38)/6
        label(i==0 ? tr("Agora","Now") : String(i+10),x,top+10,13,0xffffff,.medium,align:0.5)
        glyph(i==4 ? "cloud.sun.fill":"sun.max.fill",x,top+47,24,i==4 ? 0xffffff : 0xffe172)
        label(String(temps[i])+"°",x+1,top+65,17,0xffffff,.medium,align:0.5)
    }
}
func appWindow(_ r:R,_ kind:Int,_ lift:F=0) {
    withState {
        g.translateBy(x:r.minX,y:r.minY)
        let p=round(R(origin:.zero,size:r.size),13)
        withState {
            shadow(11+lift*5,30+lift*16,rgb(0x150c33,0.42+lift*0.14))
            fill(p,rgb(0x0a0b0e))
        }
        withState {
            shadow(2,5,rgb(0x172043,0.3))
            fill(p,rgb(0x333339))
        }
        clip(p)
        switch kind {
        case 0: picture(r.width,r.height)
        case 1: notes(r.width,r.height)
        default: weather(r.width,r.height)
        }
        line(p,rgb(0xffffff,kind==1 ? 0.34 : 0.62),1.7)
    }
}

func glass(_ frames:[R],_ vertical:Bool,_ alpha:F,_ t:F) {
    guard alpha>0 else{return}
    let shape=GlassSurface(frames:frames,vertical:vertical)
    let rect=shape.outline.boundingBoxOfPath
    withState {
        shadow(0,11,rgb(0xfff1ce,alpha*0.82))
        line(shape.outline,rgb(0xffffff,0.7*alpha),2.4)
    }
    withState {
        clip(shape.material)
        let a=P(x:rect.minX,y:rect.minY),b=P(x:rect.maxX,y:rect.maxY)
        gradient([rgb(0xffffea,alpha*0.85),rgb(0xfffdfc,alpha*0.32),rgb(0xf8e6ff,alpha*0.58),
                  rgb(0xffffff,alpha*0.18),rgb(0xe4f4ff,alpha*0.77)],a,b)
        for f in frames { line(round(f,13),rgb(0xfffbfe,0.67*alpha),2.8) }
        line(shape.outline,rgb(0xffffff,0.63*alpha),4)
        let shimmer = (t*0.72).truncatingRemainder(dividingBy:1)
        glow(rect.minX+shimmer*rect.width,rect.minY,158,0xffffff,alpha*0.93)
    }
    line(shape.outline,rgb(0xffffff,0.92*alpha),1.2)
}
func cursor(_ pos:P,_ press:F,_ direction:Int=0){
    withState {
        g.translateBy(x:pos.x,y:pos.y)
        let scale=1-0.14*press
        g.scaleBy(x:scale,y:scale)
        let p=CGMutablePath()
        if direction==0 {
            p.move(to:.zero)
            for pt in [(0,23),(6,17),(10,26),(14.5,24),(10.5,15.3),(18.4,15.3)] {
                p.addLine(to:P(x:pt.0,y:pt.1))
            }
        } else {
            if direction==2 {g.rotate(by:.pi/2)}
            p.move(to:P(x:-16,y:0))
            for (x,y) in [(-8,-8),(-8,-2),(8,-2),(8,-8),(16,0),(8,8),(8,2),(-8,2),(-8,8)] {
                p.addLine(to:P(x:x,y:y))
            }
        }
        p.closeSubpath()
        withState{shadow(1,3,rgb(0x0a0612,0.52));line(p,rgb(0xffffff),4)}
        fill(p,rgb(0x121214))
    }
}
let opens:[F]=[0.74,1.52,2.29]
func dockPoint(_ i:Int) -> P{P(x:720+F(i-4)*67,y:877)}
func dock(_ t:F) {
    let r=R(x:405,y:834,width:630,height:84)
    withState {
        shadow(4,15,rgb(0x14112e,0.21))
        box(r,27,rgb(0xbbcdff,0.37))
    }
    line(round(r,27),rgb(0xffffff,0.59),1.2)
    for i in icons.indices {
        let p=dockPoint(i)
        let active=(3...5).contains(i)
        let start=active ? opens[i-3] : -5
        let focus=pulse(t,start,0.12)+pulse(t,16.13,0.1)
        let bounce=pulse(t,start+0.12,0.085)+pulse(t,16.15,0.072)
        let side=68+focus*9
        let r=R(x:p.x-side/2,y:p.y-side/2-7*bounce-2-focus*3,width:side,height:side)
        if active && focus > 0.01 {
            glow(p.x,p.y,52,0xffffff,min(1,focus))
            line(round(r.insetBy(dx:2,dy:2),16),rgb(0xffffff,focus*0.93),2.6)
        }
        img(icons[i],r)
        if (active && t>=start) || i==0 || i==8 {dot(p.x,909,2,rgb(0xfffaff,0.85))}
    }
}
func info(_ i:UInt32,_ frame:R)->WindowInfo {
    WindowInfo(id:i,level:0,frame:frame,pid:123,processName:nil)
}
let desktop=R(x:0,y:34,width:1440,height:790)
let a=R(x:118,y:112,width:660,height:428)
let b0=R(x:944,y:176,width:456,height:321)
let b=b0.offsetBy(dx:-110,dy:-16)
let c0=R(x:1003,y:645,width:366,height:184)
let c=c0.offsetBy(dx:-167,dy:-50)
let pair=GlassJoin.nearest(moving:info(2,b),windows:[info(1,a)],screen:desktop)!.destinations()!
let trio=GlassJoin.nearest(moving:info(3,c),windows:[info(2,pair[0]),info(1,pair[1])],screen:desktop)!.destinations()!
let minButton=P(x:a.minX+43,y:a.minY+23)
let stage=cache(1440,1440){
    gradient([rgb(0xf8f9fc),rgb(0xe9ebf2)],.zero,P(x:0,y:1440))
    glow(735,554,820,0xffffff,0.97)
}
let brand=cache(620,120){
    let text=tr("Windows para Mac","Windows for Mac")
    let s:F=38
    let w=(text as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:s,weight:.semibold),.kern:-1.2]).width
    let x=(620-w-88)*0.5
    img(icons[8],R(x:x,y:15,width:87,height:87))
    label(text,x+90,18,s,0x131b2d,.semibold,space:-1.2)
    label("HYPERCUBE LABS",x+93,71,15,0x586380,.semibold,space:3.8)
}
func timeAt(_ t:F){
    img(stage,R(x:0,y:0,width:1440,height:1440))
    let open=phase(t,0.14,2.62),close=phase(t,15.97,17.67)
    let macro=phase(t,2.66,4.52),follow=phase(t,5.8,7.47)
    let widen=phase(t,8.57,10.42),zoom=phase(t,13.44,15.23),returning=phase(t,15.45,16.53)
    let mag=0.913+0.183*(open-close)+0.747*(macro-widen)+0.149*(zoom-returning)
    var center=P(x:720,y:465)
    center=blend(center,P(x:913,y:325),macro)
    center=blend(center,P(x:997,y:574),follow)
    center=blend(center,P(x:688,y:431),widen)
    center=blend(center,P(x:601,y:394),zoom)
    center=blend(center,P(x:720,y:465),returning)
    let device=R(x:-8,y:-8,width:1456,height:946)
    withState {
        g.translateBy(x:720,y:720-50*(1-open+close))
        g.scaleBy(x:mag,y:mag);g.translateBy(x:-center.x,y:-center.y)
        withState {
            shadow(26,53,rgb(0x15182d,0.24));box(device,23,rgb(0x151518))
        }
        withState {
            shadow(6,12,rgb(0x111320,0.35));box(device,23,rgb(0x0c0c10))
        }
        line(round(device,23),rgb(0x47484d),1.6)
        clip(round(display,15))
        img(wallpaper,display)
        img(menu,R(x:0,y:0,width:1440,height:34))
        let grab1=phase(t,3.66,5.01),grab2=phase(t,7.02,8.36)
        let r1=curve(b0,b,grab1).offsetBy(dx:0,dy:-7*sin(grab1 * .pi))
        let r2=curve(c0,c,grab2).offsetBy(dx:-13*sin(grab2 * .pi),dy:8*sin(grab2 * .pi))
        let p=GlassJoin.progress(t-5.12),q=GlassJoin.progress(t-8.46)
        var left=curve(a,trio[2],q)
        var top=curve(curve(r1,pair[0],p),trio[1],q)
        var bottom=curve(r2,trio[0],q)
        let dx=119*phase(t,10.32,11.08)-218*phase(t,11.18,11.99)+148*phase(t,12.04,12.64)
        let dy=66*phase(t,13.22,13.76)-94*phase(t,13.78,14.34)
        left.size.width+=dx
        top.origin.x+=dx;top.size.width-=dx;top.size.height+=dy
        bottom.origin.x+=dx;bottom.size.width-=dx;bottom.origin.y+=dy;bottom.size.height-=dy
        let boxes=[left,top,bottom]
        let held1=phase(t,3.53,3.69)-phase(t,5.08,5.22)
        let held2=phase(t,6.92,7.08)-phase(t,8.44,8.6)
        let release:F=15.48
        var pos=blend(P(x:918,y:586),dockPoint(3),phase(t,0.08,0.68),-49)
        pos=blend(pos,dockPoint(4),phase(t,1.10,1.47),-8)
        pos=blend(pos,dockPoint(5),phase(t,1.89,2.24),-8)
        pos=blend(pos,P(x:r1.minX+147,y:r1.minY+22),phase(t,2.63,3.59),14)
        pos=blend(pos,P(x:r2.minX+144,y:r2.minY+22),phase(t,5.64,6.94),-13)
        let grip1=P(x:left.maxX+6,y:339+4*sin(t*3))
        let grip2=P(x:top.midX+25,y:top.maxY+6)
        pos=blend(pos,grip1,phase(t,9.04,10.19),-49)
        pos=blend(pos,grip2,phase(t,12.69,13.15),-20)
        pos=blend(pos,minButton,phase(t,14.37,15.37),-100)
        pos=blend(pos,P(x:918,y:586),phase(t,15.84,17.52),-85)
        let alpha1=phase(t,4.17,4.51)-phase(t,5.87,6.16)
        let alpha2=phase(t,7.28,7.66)-phase(t,9.4,9.82)
        let alpha3=phase(t,10.18,10.36)-phase(t,14.46,14.9)
        let strength=phase(t,15.39,15.52)-phase(t,15.67,15.84)
        let closeRects=boxes.enumerated().map{ i,r -> R in
            let target=dockPoint(i+3)
            let start=release+0.027*F(i)
            let shrink=phase(t,start,start+0.615)
            var center=blend(P(x:r.midX,y:r.midY),target,shrink,-37)
            center.x += [F(-30),-45,27][i]*sin(shrink * .pi)
            let w=mix(r.width,48,phase(t,start,start+0.52))
            let h=mix(r.height,48,phase(t,start+0.075,start+0.65))
            let baseline=mix(815,902,phase(t,start+0.42,start+0.615))
            return R(x:center.x-w/2,y:min(center.y-h/2,baseline-h),width:w,height:h)
        }
        for i in [2,1,0] {
            let r=boxes[i],present=opens[i]
            let origin=dockPoint(i+3)
            let show=phase(t,present,present+0.42)
            let hide=phase(t,release+0.57+0.027*F(i),release+0.68+0.027*F(i))
            guard show>0,hide<1 else {continue}
            let dockBox=R(x:origin.x-25,y:origin.y-25,width:50,height:50)
            let initial=curve(dockBox,closeRects[i],show+0.016*pulse(t,present+0.42,0.066))
            withState {
                let opacity=phase(t,present,present+0.13)*(1-hide)
                g.setAlpha(opacity)
                g.translateBy(x:initial.minX,y:initial.minY)
                g.scaleBy(x:initial.width/r.width,y:initial.height/r.height)
                if show < 1 || t>release {g.beginTransparencyLayer(auxiliaryInfo:nil)}
                appWindow(R(origin:.zero,size:r.size),i,[0,held1,held2][i])
                if show < 1 || t>release {g.endTransparencyLayer()}
            }
            if (show<1 || t>release) && hide<0.97 {
                let rim=min(phase(t,present,present+0.13),1-hide)
                line(round(initial.insetBy(dx:-3,dy:-3),14),rgb(0xfff4df,rim*0.86),4.7)
            }
        }
        if alpha1>0 {glass([top,left],false,alpha1,t)}
        if alpha2>0 {glass([bottom,top,left],true,alpha2,t)}
        if alpha3>0 {glass([bottom,top,left],true,alpha3,t)}
        if strength>0 {glass([closeRects[2],closeRects[1],closeRects[0]],true,strength,t)}
        let vertical=t>10.14 && t<12.76
        let horizontal=t>13.12 && t<14.43
        if vertical || horizontal {
            let h=vertical ? grip1:grip2
            let r=vertical ? R(x:h.x-2.5,y:h.y-26,width:5,height:52):R(x:h.x-26,y:h.y-2.5,width:52,height:5)
            withState {shadow(0,5,rgb(0x0f1729,0.68));box(r,2.5,rgb(0xffffff))}
        }
        if t>15.33 && t<release+0.1 {
            let pt=P(x:minButton.x,y:minButton.y)
            box(R(x:pt.x-4,y:pt.y-0.8,width:8,height:1.6),0.7,rgb(0x835218))
            dot(pt.x,pt.y,6,rgb(0x522000,pulse(t,release,0.055)*0.45))
        }
        dock(t)
        let press=held1+held2+opens.reduce(0){$0+pulse(t,$1,0.065)}+pulse(t,release,0.062)
        cursor(pos,press,vertical ? 1 : horizontal ? 2 : 0)
    }
    let lock=1-phase(t,0.3,1.44)+phase(t,16.61,17.63)
    if lock>0 {
        withState{
            g.setAlpha(lock)
            img(brand,R(x:410,y:1181+19*(1-lock),width:620,height:120))
        }
    }
}
let arrangement = ProcessInfo.processInfo.environment["FILM"] == "Arrange"
let render = arrangement ? arrangementAt : timeAt
if CommandLine.arguments.count>2 {
    for timestamp in CommandLine.arguments.dropFirst(2) {
        autoreleasepool {
            render(Double(timestamp)!)
            let png=NSBitmapImageRep(cgImage:g.makeImage()!).representation(using:.png,properties:[:])!
            try! png.write(to:out.appendingPathComponent("shot-"+timestamp+".png"))
        }
    }
} else {
    for i in 0..<(arrangement ? 1140 : 1110) {
        autoreleasepool{
            render(F(i)/60)
            FileHandle.standardOutput.write(Data(bytesNoCopy:g.data!,count:pixels*pixels*4,deallocator:.none))
        }
    }
}
