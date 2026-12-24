import SwiftUI

struct MonitorCanvas: View {
    @Binding var desk: Desk
    let topology: Topology
    @Binding var selected: UUID?
    var grid: Int
    var titles: Bool
    @State private var start: CGRect?
    @State private var origin: CGRect?

    var body: some View {
        GeometryReader { geo in
            let bounds = topology.screens.reduce(CGRect.null) { $0.union($1.bounds) }
            let zoom = max(
                0.001, min((geo.size.width - 16) / max(1, bounds.width), (geo.size.height - 24) / max(1, bounds.height))
            )
            let dx = geo.size.width / 2 - bounds.midX * zoom
            let dy = geo.size.height / 2 - bounds.midY * zoom
            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)
                ForEach(topology.screens) { screen in
                    let a = screen.area
                    let b = screen.bounds
                    RoundedRectangle(cornerRadius: 5).fill(.secondary.opacity(0.20))
                        .frame(width: b.width * zoom, height: b.height * zoom)
                        .position(x: b.midX * zoom + dx, y: b.midY * zoom + dy)
                    Rectangle().strokeBorder(.secondary, lineWidth: 1)
                        .frame(width: a.width * zoom, height: a.height * zoom)
                        .position(x: a.midX * zoom + dx, y: a.midY * zoom + dy)
                    Text(screen.label).font(.caption2).lineLimit(1).frame(width: b.width * zoom)
                        .position(x: b.midX * zoom + dx, y: b.minY * zoom + dy + 8).zIndex(3).allowsHitTesting(false)
                }
                ForEach($desk.slots) { $slot in
                    if let s = topology.target(slot.target, from: .zero) ?? topology.screens.first {
                        let rect = slot.resolved(s).frame(in: s.area)
                        let active = selected == slot.id
                        let color = active ? Color.accentColor : Color.teal
                        RoundedRectangle(cornerRadius: 4)
                            .fill(color.opacity(active ? 0.42 : 0.18))
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(color, lineWidth: active ? 2 : 1))
                            .overlay {
                                HStack(spacing: 3) {
                                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: slot.bundle)
                                    {
                                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(
                                            width: 16, height: 16)
                                    }
                                    Text(titles && !slot.title.isEmpty ? slot.title : slot.app).font(.caption.bold())
                                        .lineLimit(1)
                                }.padding(3)
                            }
                            .clipped()
                            .frame(width: max(3, rect.width * zoom), height: max(3, rect.height * zoom))
                            .contentShape(Rectangle())
                            .onTapGesture { selected = slot.id }
                            .gesture(drag($slot, rect, s.area, zoom, false))
                            .overlay(alignment: .bottomTrailing) {
                                if active {
                                    Image(systemName: "arrow.down.right.and.arrow.up.left").font(.caption).padding(3)
                                        .background(.regularMaterial, in: Circle())
                                        .gesture(drag($slot, rect, s.area, zoom, true))
                                }
                            }
                            .position(x: rect.midX * zoom + dx, y: rect.midY * zoom + dy)
                            .zIndex(active ? 2 : 1)
                            .accessibilityLabel(slot.app)
                    }
                }
            }
        }.clipShape(RoundedRectangle(cornerRadius: 8))
    }

    func drag(_ slot: Binding<Slot>, _ rect: CGRect, _ area: CGRect, _ zoom: CGFloat, _ resize: Bool) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .global).onChanged { value in
            if start == nil {
                start = rect
                origin = area
            }
            guard var r = start, let from = origin else { return }
            selected = slot.wrappedValue.id
            let x = value.translation.width / zoom
            let y = value.translation.height / zoom
            if resize {
                r.size = CGSize(width: max(40, r.width + x), height: max(40, r.height + y))
            } else {
                r = r.offsetBy(dx: x, dy: y)
            }
            let screen = topology.containing(r)
            let a = resize ? from : (screen?.area ?? from)
            if !resize, let screen { slot.wrappedValue.target = screen.id }
            var spec = FrameSpec.capture(r, in: a)
            if grid > 0 {
                let step = 100 / CGFloat(grid)
                func snap(_ v: CGFloat) -> CGFloat { (v / step).rounded() * step }
                if resize {
                    spec.w = max(step, snap(spec.w))
                    spec.h = max(step, snap(spec.h))
                } else {
                    spec.x = snap(spec.x)
                    spec.y = snap(spec.y)
                }
            }
            slot.wrappedValue.frame = .capture(spec.frame(in: a), in: a, points: slot.wrappedValue.frame.points)
        }.onEnded { _ in
            start = nil
            origin = nil
        }
    }
}
