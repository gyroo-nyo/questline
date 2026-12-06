import SceneKit

/// The 3D Rook (design/rook-art/v2, exported by export_usd.py): every part is rigid and keyed on one 60 fps
/// timeline. Played by scene time, so the app picks a move and shows exactly the frame it wants.
enum RookScene {
    static func make(url: URL) -> (scene: SCNScene, camera: SCNNode)? {
        guard let scene = try? SCNScene(url: url, options: nil) else { return nil }
        scene.rootNode.enumerateChildNodes { n, _ in
            for k in n.animationKeys {
                guard let old = n.animationPlayer(forKey: k)?.animation else { continue }
                let a = SCNAnimation(caAnimation: shortestTurns(CAAnimation(scnAnimation: old)))
                a.usesSceneTimeBase = true   // default playback runs on the wall clock and drifts off the move ranges
                n.removeAnimation(forKey: k)
                let p = SCNAnimationPlayer(animation: a)
                n.addAnimationPlayer(p, forKey: k)
                p.play()
            }
        }
        let root = scene.rootNode
        // Three-quarter front, beak toward the screen (his tab is on the right edge), a little from above.
        let cam = SCNNode(); cam.camera = SCNCamera()
        cam.camera!.usesOrthographicProjection = true; cam.camera!.orthographicScale = 1.5
        cam.position = SCNVector3(6.2, 1.6, 7.4); cam.look(at: SCNVector3(-0.08, 0.1, 0)); root.addChildNode(cam)
        func light(_ type: SCNLight.LightType, _ intensity: CGFloat, _ color: NSColor, from p: SCNVector3?) {
            let n = SCNNode(); n.light = SCNLight(); n.light!.type = type; n.light!.intensity = intensity; n.light!.color = color
            if let p { n.position = p; n.look(at: SCNVector3(0, 0.2, 0)) }
            root.addChildNode(n)
        }
        light(.directional, 1200, .white, from: SCNVector3(3, 4, 6))                                       // soft key, front-above
        light(.directional, 1000, NSColor(red: 0.62, green: 0.78, blue: 1, alpha: 1), from: SCNVector3(-4, 3, -6)) // cool rim: keeps him off dark wallpapers
        light(.directional, 350, NSColor(red: 0.7, green: 0.75, blue: 0.9, alpha: 1), from: SCNVector3(-6, 1, 3))  // faint fill
        light(.ambient, 180, .white, from: nil)
        return (scene, cam)
    }

    /// The same Rook for the see-through overlay that covers a screen of `size` points: one scene unit is one point,
    /// the camera looks straight down −Z, and he is turned instead, so he looks exactly as in the tab
    /// (lights keep their place relative to the camera). `orient` is set between `left` and `right` as he turns.
    static func overlay(url: URL, size: CGSize, height: CGFloat) -> Overlay? {
        guard let (scene, tabCam) = make(url: url) else { return nil }
        let root = scene.rootNode
        let mover = SCNNode(), orient = SCNNode(); mover.addChildNode(orient)
        let scale = Float(height / 2.15)   // he is ~2.15 units from toes to hat
        mover.simdScale = SIMD3(repeating: scale)
        let cam = SCNNode(); cam.camera = SCNCamera()
        cam.camera!.usesOrthographicProjection = true; cam.camera!.orthographicScale = Double(size.height / 2)
        cam.camera!.zNear = 1; cam.camera!.zFar = 4000
        cam.simdPosition = SIMD3(Float(size.width / 2), Float(size.height / 2), 2000)
        for n in root.childNodes {
            if n === tabCam { continue }
            if n.light != nil {   // keep its direction relative to the tab camera
                let rel = simd_mul(simd_inverse(tabCam.simdWorldTransform), n.simdWorldTransform)
                n.removeFromParentNode(); cam.addChildNode(n); n.simdTransform = rel
            } else {
                n.removeFromParentNode(); orient.addChildNode(n)
            }
        }
        let mirror = SCNNode(); mirror.simdPosition = SIMD3(-tabCam.simdPosition.x, tabCam.simdPosition.y, tabCam.simdPosition.z)
        mirror.look(at: SCNVector3(0.08, 0.1, 0))
        let left = tabCam.simdWorldOrientation.inverse, right = mirror.simdWorldOrientation.inverse
        tabCam.removeFromParentNode()
        root.addChildNode(cam); root.addChildNode(mover)
        orient.simdOrientation = left
        let feet = -left.act(SIMD3(0, -1.01, 0)).y * scale   // his toes sit this far below the model's origin
        return Overlay(scene: scene, camera: cam, mover: mover, orient: orient, left: left, right: right, feet: feet)
    }

    struct Overlay {
        let scene: SCNScene, camera: SCNNode, mover: SCNNode, orient: SCNNode
        let left: simd_quatf, right: simd_quatf
        let feet: Float
    }

    /// Neighbouring quaternion keys with opposite signs make a part spin the long way round between frames.
    static func shortestTurns(_ a: CAAnimation) -> CAAnimation {
        if let g = a as? CAAnimationGroup { g.animations = g.animations?.map(shortestTurns); return g }
        guard let k = a as? CAKeyframeAnimation, k.keyPath == "orientation", let values = k.values as? [NSValue] else { return a }
        var prev: SCNVector4?
        k.values = values.map { v in
            var q = v.scnVector4Value
            if let p = prev {
                // Split up: one long sum timed out the type checker on CI's Xcode.
                let xy: CGFloat = p.x * q.x + p.y * q.y
                let zw: CGFloat = p.z * q.z + p.w * q.w
                if xy + zw < 0 { q = SCNVector4(-q.x, -q.y, -q.z, -q.w) }
            }
            prev = q
            return NSValue(scnVector4: q)
        }
        return k
    }
}
