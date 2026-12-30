import AppKit
@testable import Rectangle

// Keep the example independent of the user's real screens and open documents.
private let displays: [Monitor] = [
    ("Ultrawide", R(x:0,y:0,width:3440,height:1440)),
    ("HDMI", R(x:-1920,y:360,width:1920,height:1080)),
    ("MacBook", R(x:1370,y:1440,width:1512,height:982))
].map { Monitor(id:$0.0,name:$0.0,bounds:$0.1,area:$0.1,builtIn:$0.0=="MacBook") }
private let original = DisplayArrangement(Topology(screens:displays.map { screen in
    var m=screen
    m.bounds=m.bounds.offsetBy(dx:-1370,dy:-1440)
    return m
}))!
private let arranged = original.dropping("MacBook",translation:CGSize(width:-1765,height:0))!
private let grid = cache(1192,648) {
    box(R(x:0,y:0,width:1192,height:648),23,rgb(0x101727))
    for y in stride(from:16,through:635,by:24) {
        for x in stride(from:16,through:1180,by:24) { dot(F(x),F(y),1.1,rgb(0xffffff,0.17)) }
    }
}

private func mapScene(_ t:F) {
    let drag=phase(t,8.85,10.62)
    let held=phase(t,8.62,8.85)-phase(t,10.65,10.91)
    let save:F=12.24,keep:F=13.88
    let pending = t >= save && t < keep
    let s:F=0.197
    let base=P(x:720-760*s,y:720-1211*s)
    let panel=R(x:92,y:264,width:1256,height:908)
    withState { shadow(28,61,rgb(0x17284b,0.23));box(panel,36,rgb(0xfcfcfe)) }
    line(round(panel,36),rgb(0xffffff),2)
    label(tr("Disposição das telas","Display arrangement"),135,298,39,0x12182b,.bold,space:-1.2)
    label(tr("Arraste as telas. Salve para testar por 15 segundos.","Move your displays. Save to try the layout for 15 seconds."),
          136,352,24,0x545b6c)
    img(grid,R(x:124,y:396,width:1192,height:648))
    var mouse=P.zero
    for display in displays {
        let name=display.name
        let offset=arranged.frames["Ultrawide"]!.origin
        let r=curve(display.bounds,arranged.frames[name]!.offsetBy(dx:-offset.x,dy:-offset.y),drag)
        let selected=display.builtIn && t>8.65 && t<save
        let f=R(x:base.x+r.minX*s,y:base.y+r.minY*s+(display.builtIn ? 29*sin(drag * .pi) : 0),
                width:r.width*s,height:r.height*s).insetBy(dx:4,dy:4)
        let p=round(f,18)
        withState {
            shadow(9+held*13,20,rgb(0x000311,0.43));fill(p,rgb(0x182540))
        }
        withState {
            clip(p)
            gradient(selected ? [rgb(0x058efb),rgb(0x5148d4)] : [rgb(0x3966aa),rgb(0x1c2e60)],
                     P(x:f.midX,y:f.minY),P(x:f.midX,y:f.maxY))
        }
        line(p,selected ? rgb(0x69efff) : rgb(0xffffff,0.42),selected ? 3:1.6)
        if display.builtIn { box(R(x:f.minX+14,y:f.minY+11,width:f.width-28,height:7),3.5,rgb(0xffffff)) }
        label(name,f.midX,f.midY-37,33,0xffffff,.semibold,align:0.5,space:-0.7)
        label("\(Int(r.width)) × \(Int(r.height))",f.midX,f.midY+10,23,0xd5e6ff,.medium,align:0.5)
        if display.builtIn { mouse=P(x:f.midX+64,y:f.midY+46) }
    }
    let editing=t>10.72 && t<save
    if pending {
        label(tr("Manter esta disposição?","Keep this arrangement?"),146,1091,27,0x1a2237,.semibold)
        label(tr("Restaurar em ","Reverting in ")+String(15-Int(t-save))+" s",520,1095,22,0x505973)
    } else {
        label(tr("MacBook sob a divisão","MacBook below the seam"),146,1091,26,0x364363,.medium)
    }
    if editing || pending {
        label(pending ? tr("Restaurar agora","Revert now") : tr("Descartar","Discard"),1110,1092,25,0x35405b,.medium,align:1)
    }
    let center=P(x:1224,y:1107)
    let click=pulse(t,save,0.095)+pulse(t,keep,0.095)
    box(R(x:1133,y:1075,width:182,height:64).insetBy(dx:click*4,dy:click*2),19,rgb(click>0.53 ? 0x0646aa:0x0868ef))
    let title=pending ? tr("Manter","Keep") : editing ? tr("Salvar","Save") : tr("Concluído","Done")
    label(title,center.x,1090,26,0xffffff,.semibold,align:0.5)
    var pos=blend(P(x:843,y:670),mouse,phase(t,7.6,8.5),-51)
    pos=blend(pos,P(x:1265,y:1114),phase(t,10.96,12.08),-44)
    pos=blend(pos,P(x:1014,y:924),phase(t,14.04,14.95),-38)
    withState {g.translateBy(x:pos.x,y:pos.y);g.scaleBy(x:1.48,y:1.48);cursor(.zero,held+click)}
}

// Physical panel sizes (mm), including the calibrated 26% split on the laptop.
// The active area, not its pixel count, determines the cursor height.
private let desk:ThreeDisplayDesk = {
    precondition(arranged.valid)
    let external:[R] = [R(x:0,y:-339,width:802,height:339), R(x:-708,y:-399,width:708,height:399)]
    let panels=external+[R(x:-301*395/1512.0,y:0,width:301,height:196)]
    return ThreeDisplayDesk(displays.enumerated().map { i,screen in
        var m=screen
        m.bounds=arranged.frames[m.id]!
        return PhysicalDisplay(screen:m,size:panels[i].size,calibration:.init(),frame:panels[i])
    })!
}()
private let scale:F=0.836
private func projection(_ p:P) -> P { P(x:681+p.x*scale,y:772+p.y*scale) }
private let upper:[PhysicalDisplay] = [desk.left,desk.right]
private let monitorScene=cache(1440,1440) {
    img(stage,R(x:0,y:0,width:1440,height:1440))
    for (i,d) in (upper+[desk.laptop]).enumerated() {
        let book=d.screen.builtIn
        let r=R(origin:projection(d.frame.origin),size:CGSize(width:d.frame.width*scale,height:d.frame.height*scale))
            .insetBy(dx:9,dy:9)
        let bezel=r.insetBy(dx:-7,dy:-7)
        withState {shadow(9,20,rgb(0x10182e,0.3));box(bezel,12,rgb(0x0b0c11))}
        line(round(bezel,12),rgb(0x46495b),1.5)
        withState {
            clip(round(r,6))
            let ratio=F(wallpaper.width)/F(wallpaper.height)
            let w=max(r.width,r.height*ratio)
            img(wallpaper,R(x:r.midX-w/2,y:r.midY-w/ratio/2,width:w,height:w/ratio))
            let ratio2:F = book ? 0.152 : i==0 ? 0.29:0.324
            g.translateBy(x:r.midX,y:r.midY);g.scaleBy(x:ratio2,y:ratio2)
            if book {
                img(menu,R(x:-820,y:-498,width:1640,height:36))
                appWindow(R(x:-606,y:-375,width:1212,height:751),0)
            } else if i==0 {
                appWindow(R(x:-829,y:-331,width:798,height:662),1)
                appWindow(R(x:4,y:-331,width:807,height:662),2)
            } else {
                appWindow(R(x:-932,y:-344,width:1122,height:688),0)
                appWindow(R(x:212,y:-344,width:720,height:688),1)
            }
        }
        if book {
            let base=R(x:bezel.minX-15,y:bezel.maxY-1,width:bezel.width+30,height:10)
            box(base,5,rgb(0x777e91));box(R(x:base.midX-25,y:base.minY,width:50,height:4),2,rgb(0x363945))
        }
        let y=book ? bezel.maxY+35:bezel.minY-110
        label(d.screen.name,r.midX,y,33,0x191f32,.semibold,align:0.5,space:-0.8)
        label("\(Int(d.screen.bounds.width)) × \(Int(d.screen.bounds.height))",r.midX,y+45,27,0x475678,.medium,align:0.5)
    }
}
private func trace(_ t:F)->P {
    let seam=desk.seam,book=desk.laptop
    let x1=(book.frame.minX+seam)/2, x2=(seam+book.frame.maxX)/2
    let x=mix(x1,x2,phase(t,11.2,12.22))
    let monitor=desk.target(from:book,side:.top,mm:x)!
    let native=monitor.coordinate(.bottom,mm:x)
    let physical=monitor.millimeters(.bottom,at:P(x:native,y:monitor.screen.bounds.maxY))
    let up=phase(t,8.37,9.65)-phase(t,10,11.16)+phase(t,12.27,13.53)
    let y=mix(96,desk.guideHeight,up)
    var point=P(x:physical,y:y)
    if t>13.6 {
        let mm=desk.right.millimeters(.left,at:P(x:0,y:desk.right.screen.bounds.midY))
        let aligned=desk.left.coordinate(.right,mm:mm)
        let line=desk.left.millimeters(.right,at:P(x:0,y:aligned))
        point.y=line
        point.x+=310*phase(t,13.6,14.5)-825*phase(t,14.63,16.1)+825*phase(t,16.25,17.74)
    }
    return projection(point)
}
private func passage(_ t:F) {
    img(monitorScene,R(x:0,y:0,width:1440,height:1440))
    let horizontal=phase(t,13.64,14.45)-phase(t,17.85,18.52)
    let pt=trace(t)
    if horizontal>0 {
        for (i,n) in [0xffcd36,0x53f6ff].enumerated() {
            let r=R(x:i==0 ? 465:692,y:pt.y-2,width:205,height:4)
            withState { shadow(1,3,rgb(0x13192a,0.7));box(r,2,rgb(n,horizontal)) }
        }
    }
    for i in 1...16 {
        let p=trace(t-F(i)*0.012)
        dot(p.x,p.y,5-F(i)*0.26,rgb(0xffffff,0.82-F(i)*0.05))
    }
    let radius=33+1.6*sin(t*5)
    dot(pt.x,pt.y,radius,rgb(0x055fff,0.25))
    line(round(R(x:pt.x-radius,y:pt.y-radius,width:2*radius,height:2*radius),radius),rgb(0xffffff,0.97),2.7)
    withState {g.translateBy(x:pt.x,y:pt.y);g.scaleBy(x:1.56,y:1.56);cursor(.zero,0)}
}

func arrangementAt(_ t:F) {
    let swap=phase(t,7.11,7.98)
    img(stage,R(x:0,y:0,width:1440,height:1440))
    if swap<1 {withState {g.translateBy(x:-1580*swap,y:0);mapScene(t+7.35)}}
    if swap>0 {withState {g.translateBy(x:1580*(1-swap),y:0);passage(t)}}
    let chapters:[(F,String)]=[
        (0,tr("Posicione suas telas.","Arrange your displays.")),
        (3.74,tr("Teste antes de confirmar.","Try it before you commit.")),
        (7.48,tr("Suba pela esquerda.","Move up on the left.")),
        (11.31,tr("Agora pela direita.","Now try the right.")),
        (14.11,tr("Atravesse na mesma altura.","Cross at the same height."))
    ]
    for (i,entry) in chapters.enumerated() {
        let show=i==0 ? 1:phase(t,entry.0,entry.0+0.45)
        let hide=i+1==chapters.count ? 0:phase(t,chapters[i+1].0-0.35,chapters[i+1].0)
        if show>hide {
            label(entry.1,720,90+24*(1-show)-18*hide,69,0x151d2f,.semibold,align:0.5,space:-2.6,alpha:show-hide)
        }
    }
    img(brand,R(x:410,y:1248,width:620,height:120))
}
