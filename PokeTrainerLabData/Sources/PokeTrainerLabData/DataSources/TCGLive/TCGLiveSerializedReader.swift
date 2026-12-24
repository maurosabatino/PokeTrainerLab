import Foundation

/// Bounded Unity serialized-file reader for texture and material records.
enum TCGLiveSerializedReader {
    private static let maximumDecoded = 32 * 1024 * 1024
    /// Unity's standard shared type-tree string table. These offsets are part
    /// of the file format, not game-specific field offsets.
    private static let common: [Int: String] = {
        let constants = [
            "AABB",
            "AnimationClip",
            "AnimationCurve",
            "AnimationState",
            "Array",
            "Base",
            "BitField",
            "bitset",
            "bool",
            "char",
            "ColorRGBA",
            "Component",
            "data",
            "deque",
            "double",
            "dynamic_array",
            "FastPropertyName",
            "first",
            "float",
            "Font",
            "GameObject",
            "Generic Mono",
            "GradientNEW",
            "GUID",
            "GUIStyle",
            "int",
            "list",
            "long long",
            "map",
            "Matrix4x4f",
            "MdFour",
            "MonoBehaviour",
            "MonoScript",
            "m_ByteSize",
            "m_Curve",
            "m_EditorClassIdentifier",
            "m_EditorHideFlags",
            "m_Enabled",
            "m_ExtensionPtr",
            "m_GameObject",
            "m_Index",
            "m_IsArray",
            "m_IsStatic",
            "m_MetaFlag",
            "m_Name",
            "m_ObjectHideFlags",
            "m_PrefabInternal",
            "m_PrefabParentObject",
            "m_Script",
            "m_StaticEditorFlags",
            "m_Type",
            "m_Version",
            "Object",
            "pair",
            "PPtr<Component>",
            "PPtr<GameObject>",
            "PPtr<Material>",
            "PPtr<MonoBehaviour>",
            "PPtr<MonoScript>",
            "PPtr<Object>",
            "PPtr<Prefab>",
            "PPtr<Sprite>",
            "PPtr<TextAsset>",
            "PPtr<Texture>",
            "PPtr<Texture2D>",
            "PPtr<Transform>",
            "Prefab",
            "Quaternionf",
            "Rectf",
            "RectInt",
            "RectOffset",
            "second",
            "set",
            "short",
            "size",
            "SInt16",
            "SInt32",
            "SInt64",
            "SInt8",
            "staticvector",
            "string",
            "TextAsset",
            "TextMesh",
            "Texture",
            "Texture2D",
            "Transform",
            "TypelessData",
            "UInt16",
            "UInt32",
            "UInt64",
            "UInt8",
            "unsigned int",
            "unsigned long long",
            "unsigned short",
            "vector",
            "Vector2f",
            "Vector3f",
            "Vector4f",
            "m_ScriptingClassIdentifier",
            "Gradient",
            "Type*",
            "int2_storage",
            "int3_storage",
            "BoundsInt",
            "m_CorrespondingSourceObject",
            "m_PrefabInstance",
            "m_PrefabAsset",
            "FileSize",
            "Hash128",
            "RenderingLayerMask",
            "fixed_array",
            "EntityId",
            "LoadableObjectId",
            "LoadableSceneId"
        ]
        var result: [Int: String] = [:], offset = 0
        for s in constants {
            result[offset] = s
            offset += s.utf8.count + 1
        }
        return result
    }()

    private struct Node {
        let level: Int
        let type: String
        let name: String
        let size: Int
        let flags: Int
    }

    private struct Tree { let id: Int
        let nodes: [Node]
        let ends: [Int]
    }

    private enum Field { case integer(Int)
        case string(String)
        case bytes(Data)
    }

    private static func readTree(_ reader: inout LiveBytes) throws -> Tree {
        let id = try reader.int32()
        _ = try reader.u8()
        try reader.skip(2)
        if id == 114 {
            try reader.skip(16)
        }
        try reader.skip(16)
        let count = try reader.count(8192), stringSize = try reader.count(512 * 1024)
        let packed = try reader.take(count * 32)
        let strings = try reader.take(stringSize)
        func name(_ key: Int) throws -> String {
            if key & 0x8000_0000 != 0 {
                // Older/newer type tables can have additional standard names;
                // unknown fixed-size fields can still be skipped safely.
                return common[key & 0x7FFF_FFFF] ?? "unknown"
            }
            var str = LiveBytes(data: strings, offset: key)
            return try str.cstring()
        }
        var r = LiveBytes(data: packed, little: true)
        var nodes: [Node] = []
        for _ in 0 ..< count {
            try r.skip(2)
            let level = try Int(r.u8())
            try r.skip(1)
            let type = try name(r.uint32())
            let field = try name(r.uint32())
            let size = try r.int32()
            try r.skip(4)
            let flags = try r.uint32()
            try r.skip(8)
            guard level <= 64, nodes.last.map({ level <= $0.level + 1 }) ?? (level == 0) else { throw TCGLiveBundleError.malformed }
            nodes.append(.init(level: level, type: type, name: field, size: size, flags: flags))
        }
        try reader.skip(reader.count(8192) * 4)
        guard !nodes.isEmpty, nodes[0].level == 0 else { throw TCGLiveBundleError.malformed }
        // Each node is pushed and popped once, even for large malformed trees.
        var ends = Array(repeating: nodes.count, count: nodes.count)
        var ancestors: [Int] = []
        for i in nodes.indices {
            while let last = ancestors.last, nodes[last].level >= nodes[i].level {
                ends[last] = i
                ancestors.removeLast()
            }
            ancestors.append(i)
        }
        guard ends[0] == nodes.count else { throw TCGLiveBundleError.malformed }
        return Tree(id: id, nodes: nodes, ends: ends)
    }

    private static func fields(object: Data, tree: Tree) throws -> [String: Field] {
        var r = LiveBytes(data: object, little: true)
        var values: [String: Field] = [:]
        func visit(_ i: Int, _ parent: String) throws {
            let n = tree.nodes[i], end = tree.ends[i]
            let key = i == 0 ? "" : parent.isEmpty ? n.name : parent + "." + n.name
            if n.type == "string" {
                values[key] = try .string(r.string())
            } else if n.type == "TypelessData" {
                values[key] = try .bytes(r.take(r.count(maximumDecoded)))
            } else if i + 1 < end, tree.nodes[i + 1].type == "Array" {
                let arr = i + 1
                guard arr + 2 < tree.ends[arr] else { throw TCGLiveBundleError.malformed }
                let length = try r.count(maximumDecoded)
                let element = tree.nodes[arr + 2]
                guard element.size > 0, element.size <= 32, length <= maximumDecoded / element.size,
                      tree.ends[arr + 2] == arr + 3, element.flags & 0x4000 == 0 else { throw TCGLiveBundleError.unsupported }
                try r.skip(length * element.size)
                if tree.nodes[arr].flags & 0x4000 != 0 {
                    try r.align(4)
                }
            } else if i + 1 < end {
                var j = i + 1
                while j < end {
                    try visit(j, key)
                    j = tree.ends[j]
                }
            } else if (1 ... 8).contains(n.size), [
                "bool",
                "char",
                "UInt8",
                "SInt8",
                "short",
                "SInt16",
                "UInt16",
                "unsigned short",
                "int",
                "SInt32",
                "UInt32",
                "unsigned int",
                "long long",
                "SInt64",
                "UInt64",
                "unsigned long long",
                "FileSize"
            ].contains(n.type) {
                let u = try r.number(n.size)
                if let v = Int(exactly: u) {
                    values[key] = .integer(v)
                }
            } else {
                guard n.size >= 0 else { throw TCGLiveBundleError.unsupported }
                try r.skip(n.size)
            }
            if n.flags & 0x4000 != 0 {
                try r.align(4)
            }
        }
        try visit(0, "")
        guard r.offset == object
            .count || (r.offset < object.count && object.count - r.offset <= 3 && object[r.offset...].allSatisfy { $0 == 0 })
        else {
            throw TCGLiveBundleError.malformed
        }
        return values
    }

    static func readObjects(_ file: Data, entries: [String: Data], selectedTextures: Set<String>? = nil) throws -> TCGLiveMaterialBundle {
        var r = LiveBytes(data: file)
        try r.skip(8)
        guard try r.uint32() == 22 else { throw TCGLiveBundleError.unsupported }
        try r.skip(4)
        guard try r.u8() == 0 else { throw TCGLiveBundleError.unsupported }
        try r.skip(3)
        _ = try r.uint32()
        guard try r.uint64() == file.count else { throw TCGLiveBundleError.malformed }
        let dataOffset = try r.uint64()
        try r.skip(8)
        r.little = true
        _ = try r.cstring()
        _ = try r.int32()
        guard try r.u8() == 1 else { throw TCGLiveBundleError.unsupported }
        let count = try r.count(64)
        var trees: [Tree] = []
        for _ in 0 ..< count {
            try trees.append(readTree(&r))
        }
        let objectCount = try r.count(512)
        var textures: [String: TCGLiveTexture] = [:], materials: [String: TCGLiveMaterial] = [:]
        var totalObjectBytes = 0, totalTextureBytes = 0
        for _ in 0 ..< objectCount {
            try Task.checkCancellation()
            try r.align(4)
            try r.skip(8)
            let relative = try r.uint64(), size = try r.uint32(), ti = try r.int32()
            guard dataOffset <= file.count, relative <= file.count - dataOffset, size <= file.count - dataOffset - relative,
                  trees.indices.contains(ti), size <= maximumDecoded - totalObjectBytes else { throw TCGLiveBundleError.malformed }
            totalObjectBytes += size
            let tree = trees[ti]
            guard tree.id == 28 || (tree.id == 114 && selectedTextures == nil) else { continue }
            let start = dataOffset + relative
            let f = try fields(object: file.subdata(in: start ..< start + size), tree: tree)
            func text(_ key: String) -> String? {
                if case let .string(v) = f[key], !v.isEmpty {
                    return v
                }
                return nil
            }
            func number(_ key: String) -> Int? {
                if case let .integer(v) = f[key] {
                    return v
                }
                return nil
            }
            if tree.id == 114 {
                guard let name = text("m_Name"), name == "MaterialManifest" || name.hasPrefix("MaterialManifest_") else { continue }
                guard let front = text("_c"), let effect = text("_f"), materials[name] == nil else { throw TCGLiveBundleError.malformed }
                materials[name] = .init(
                    name: name,
                    front: front,
                    whiteprint: text("_w"),
                    etch: text("_e"),
                    coldFoil: text("_cf"),
                    composite: text("_cc"),
                    effect: effect
                )
            } else {
                guard let name = text("m_Name"), let w = number("m_Width"), let h = number("m_Height"),
                      let format = number("m_TextureFormat"),
                      (1 ... 2048).contains(w), (1 ... 2048).contains(h), textures[name] == nil else { throw TCGLiveBundleError.malformed }
                if let selectedTextures, !selectedTextures.contains(name) { continue }
                let bytes: Data
                if case let .bytes(inline) = f["image data"], !inline.isEmpty {
                    bytes = inline
                } else {
                    guard let path = text("m_StreamData.path"), path.hasPrefix("archive:/"),
                          let offset = number("m_StreamData.offset"), let size = number("m_StreamData.size"),
                          let fileName = path.split(separator: "/").last,
                          let entry = entries[String(fileName)], offset >= 0, offset <= entry.count,
                          size > 0, size <= entry.count - offset else { throw TCGLiveBundleError.malformed }
                    bytes = entry.subdata(in: offset ..< offset + size)
                }
                guard bytes.count <= maximumDecoded - totalTextureBytes else { throw TCGLiveBundleError.tooLarge }
                totalTextureBytes += bytes.count
                textures[name] = .init(width: w, height: h, format: format, bytes: bytes)
            }
        }
        guard r.offset <= dataOffset, !textures.isEmpty else { throw TCGLiveBundleError.malformed }
        if let selectedTextures {
            guard Set(textures.keys) == selectedTextures else { throw TCGLiveBundleError.malformed }
            return .init(textures: textures, materials: [:])
        }
        guard !materials.isEmpty else { throw TCGLiveBundleError.malformed }
        for material in materials.values {
            guard [material.front, material.whiteprint, material.etch, material.coldFoil].compactMap({ $0 })
                .allSatisfy({ textures[$0] != nil })
            else {
                throw TCGLiveBundleError.malformed
            }
        }
        return .init(textures: textures, materials: materials)
    }
}
