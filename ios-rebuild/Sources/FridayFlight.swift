import Foundation

/// One route per layout event. Neither wall time nor idle time picks a destination.
struct FridayFlight {
    enum Purpose: String { case rest, conversation, guidance, clearance, keyboard, workspace, interaction }
    enum Phase { case resting, compressing, travelling, restoring }
    private(set) var purpose: Purpose = .rest
    private(set) var phase: Phase = .resting
    private(set) var position: CGPoint
    private(set) var velocity = CGPoint.zero
    private(set) var compression = 0.0
    private var stops = [CGPoint]()
    private var origin: CGPoint
    private var elapsed = 0.0
    var target: CGPoint { stops.last ?? position }
    var moving: Bool { phase != .resting }
    init(_ start: CGPoint) { position = start; origin = start }

    /// Test the entire footprint, including the elbow. A newly covered starting
    /// position may leave its own obstacle, but never enter another one.
    static func route(_ p:CGPoint,_ q:CGPoint,in b:CGRect,diameter:CGFloat,avoiding obstacles:[CGRect]) -> [CGPoint] {
        guard p != q, SingularityPolicy.clamp(q,b) == q else { return [] }
        let margin = max(44,diameter)/2+4
        let walls = obstacles.filter { !$0.isNull && !$0.isEmpty }.map { $0.insetBy(dx:-margin,dy:-margin) }
        guard !walls.contains(where:{$0.contains(q)}) else { return [] }
        func clear(_ a:CGPoint,_ z:CGPoint) -> Bool {
            let sweep = CGRect(x:min(a.x,z.x),y:min(a.y,z.y),width:abs(a.x-z.x),height:abs(a.y-z.y)).insetBy(dx:-0.1,dy:-0.1)
            return !walls.contains { wall in
                if a == p && wall.contains(a) { return wall.contains(z) }
                return wall.intersects(sweep)
            }
        }
        func path(_ points:[CGPoint]) -> [CGPoint]? {
            var prev = p, stops = [CGPoint]()
            for point in points where prev != point {
                guard clear(prev,point) else { return nil }
                stops.append(point)
                prev = point
            }
            return stops
        }
        for x in [p.x,q.x,b.minX,b.maxX] {
            if let r = path([CGPoint(x:x,y:p.y),CGPoint(x:x,y:q.y),q]) { return r }
        }
        for y in [b.minY,b.maxY] {
            if let r = path([CGPoint(x:p.x,y:y),CGPoint(x:q.x,y:y),q]) { return r }
        }
        return []
    }

    mutating func request(_ goal:CGPoint,reason:Purpose,bounds:CGRect,diameter:CGFloat,avoiding:[CGRect]) {
        let route = Self.route(position,goal,in:bounds,diameter:diameter,avoiding:avoiding)
        if route == stops && moving { return }
        origin = position
        elapsed = 0
        velocity = .zero
        purpose = reason
        stops = route
        if stops.isEmpty {
            phase = compression > 0 ? .restoring : .resting
        } else { phase = .compressing }
    }

    mutating func step(_ interval:Double,rate:CGFloat) {
        guard moving,interval.isFinite,interval > 0 else { return }
        let dt = min(0.05,interval)
        switch phase {
        case .resting: break
        case .compressing:
            compression = min(1,compression+dt/0.23)
            if compression >= 1 { phase = .travelling }
        case .travelling:
            guard let next = stops.first else { phase = .restoring;return }
            let dx = next.x-origin.x,dy = next.y-origin.y
            let duration = max(0.18,Double(hypot(dx,dy))/(340*Double(min(2,max(0.5,rate)))))
            elapsed += dt
            let u = min(1,elapsed/duration)
            let t = u*u*u*(10+u*(-15+6*u))
            let v = 30*u*u*(1-u)*(1-u)/duration
            velocity = CGPoint(x:dx*v,y:dy*v)
            position = CGPoint(x:origin.x+dx*t,y:origin.y+dy*t)
            if u >= 1 {
                position = next; origin = next; stops.removeFirst()
                elapsed = 0; velocity = .zero
                if stops.isEmpty { phase = .restoring }
            }
        case .restoring:
            compression = max(0,compression-dt/0.31)
            if compression == 0 { phase = .resting; purpose = .rest }
        }
    }
}
