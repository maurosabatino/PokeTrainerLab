import Foundation

struct MalieImagesDTO: Decodable {
    let tcgl: MalieTCGLImagesDTO?
}

struct MalieTCGLImagesDTO: Decodable {
    let tex: MalieImageVariantDTO?
    let png: MalieImageVariantDTO?
    let jpg: MalieImageVariantDTO?
}

struct MalieImageVariantDTO: Decodable {
    let front: URL?
    let foil: URL?
    let etch: URL?
}
