import Foundation
import ImageIO
import SceneKit

/// Minimal glTF 2.0 binary (.glb) reader for SceneKit: triangle meshes with positions, normals, UVs and
/// PBR materials (base color, metallic-roughness and normal textures). Enough for the racket model
/// (Resources/TennisRacket.glb); no skins, animations or nested nodes. Behaviour follows the old app's loader.
enum GLBLoader {
    struct LoadError: Error {}

    static func load(url: URL) throws -> SCNNode {
        let data = try Data(contentsOf: url)
        guard data.count > 20, data.prefix(4) == Data("glTF".utf8) else { throw LoadError() }
        let jsonLength = Int(data.u32(at: 12))
        guard 20 + jsonLength + 8 <= data.count,
              let json = try JSONSerialization.jsonObject(with: data.subdata(in: 20..<(20 + jsonLength))) as? [String: Any]
        else { throw LoadError() }
        let bin = data.subdata(in: (20 + jsonLength + 8)..<data.count)

        let accessors = json["accessors"] as? [[String: Any]] ?? []
        let views = json["bufferViews"] as? [[String: Any]] ?? []
        let images = json["images"] as? [[String: Any]] ?? []
        let textures = json["textures"] as? [[String: Any]] ?? []
        let materials = json["materials"] as? [[String: Any]] ?? []

        func start(_ a: [String: Any]) -> (base: Int, stride: Int?, count: Int) {
            let v = views[a["bufferView"] as? Int ?? 0]
            return ((v["byteOffset"] as? Int ?? 0) + (a["byteOffset"] as? Int ?? 0), v["byteStride"] as? Int,
                    a["count"] as? Int ?? 0)
        }

        func floats(_ index: Int, _ n: Int) -> [Float] {
            let (base, stride, count) = start(accessors[index])
            let step = stride ?? n * 4
            var out = [Float](repeating: 0, count: count * n)
            bin.withUnsafeBytes { raw in
                for i in 0..<count {
                    for c in 0..<n { out[i * n + c] = raw.loadUnaligned(fromByteOffset: base + i * step + c * 4, as: Float.self) }
                }
            }
            return out
        }

        func indices(_ index: Int) -> [UInt32] {
            let a = accessors[index]
            let (base, _, count) = start(a)
            let type = a["componentType"] as? Int ?? 5123
            return bin.withUnsafeBytes { raw in
                (0..<count).map { i in
                    switch type {
                    case 5121: UInt32(raw.load(fromByteOffset: base + i, as: UInt8.self))
                    case 5125: raw.loadUnaligned(fromByteOffset: base + i * 4, as: UInt32.self)
                    default: UInt32(raw.loadUnaligned(fromByteOffset: base + i * 2, as: UInt16.self))
                    }
                }
            }
        }

        var cache: [Int: CGImage] = [:]
        func image(_ texture: Int) -> CGImage? {
            guard texture < textures.count, let src = textures[texture]["source"] as? Int else { return nil }
            if let c = cache[src] { return c }
            guard src < images.count, let vi = images[src]["bufferView"] as? Int else { return nil }
            let v = views[vi]
            let off = v["byteOffset"] as? Int ?? 0
            let bytes = bin.subdata(in: off..<(off + (v["byteLength"] as? Int ?? 0)))
            guard let s = CGImageSourceCreateWithData(bytes as CFData, nil),
                  let img = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return nil }
            cache[src] = img
            return img
        }

        func material(_ index: Int?) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            guard let index, index < materials.count else { return m }
            let spec = materials[index]
            m.name = spec["name"] as? String
            m.isDoubleSided = spec["doubleSided"] as? Bool ?? false
            let pbr = spec["pbrMetallicRoughness"] as? [String: Any] ?? [:]
            if let t = (pbr["baseColorTexture"] as? [String: Any])?["index"] as? Int, let img = image(t) {
                m.diffuse.contents = img
            } else if let c = pbr["baseColorFactor"] as? [Double], c.count >= 3 {
                m.diffuse.contents = CGColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: c.count > 3 ? c[3] : 1)
            }
            m.metalness.contents = pbr["metallicFactor"] as? Double ?? 1
            m.roughness.contents = pbr["roughnessFactor"] as? Double ?? 1
            if let t = (pbr["metallicRoughnessTexture"] as? [String: Any])?["index"] as? Int, let img = image(t) {
                m.roughness.contents = img
                m.roughness.textureComponents = .green  // glTF packs roughness in G
            }
            if let t = (spec["normalTexture"] as? [String: Any])?["index"] as? Int, let img = image(t) {
                m.normal.contents = img
            }
            return m
        }

        let root = SCNNode()
        for mesh in json["meshes"] as? [[String: Any]] ?? [] {
            for prim in mesh["primitives"] as? [[String: Any]] ?? [] {
                guard let attrs = prim["attributes"] as? [String: Int], let pos = attrs["POSITION"],
                      let idx = prim["indices"] as? Int else { continue }
                let p = floats(pos, 3)
                var sources = [SCNGeometrySource(vertices: stride(from: 0, to: p.count, by: 3).map {
                    SCNVector3(p[$0], p[$0 + 1], p[$0 + 2])
                })]
                if let n = attrs["NORMAL"] {
                    let f = floats(n, 3)
                    sources.append(SCNGeometrySource(normals: stride(from: 0, to: f.count, by: 3).map {
                        SCNVector3(f[$0], f[$0 + 1], f[$0 + 2])
                    }))
                }
                if let t = attrs["TEXCOORD_0"] {
                    let f = floats(t, 2)
                    sources.append(SCNGeometrySource(textureCoordinates: stride(from: 0, to: f.count, by: 2).map {
                        CGPoint(x: CGFloat(f[$0]), y: CGFloat(f[$0 + 1]))
                    }))
                }
                let geometry = SCNGeometry(sources: sources,
                                           elements: [SCNGeometryElement(indices: indices(idx), primitiveType: .triangles)])
                geometry.materials = [material(prim["material"] as? Int)]
                root.addChildNode(SCNNode(geometry: geometry))
            }
        }
        guard !root.childNodes.isEmpty else { throw LoadError() }
        return root
    }
}

private extension Data {
    func u32(at offset: Int) -> UInt32 { withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self) } }
}
