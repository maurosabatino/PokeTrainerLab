import Foundation

struct MalieSetIndexDTO: Decodable {
    let setsByLanguage: [String: [MalieSetIndexEntryDTO]]

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKey.self)
        var result: [String: [MalieSetIndexEntryDTO]] = [:]

        for key in container.allKeys {
            if let entries = try? container.decode([MalieSetIndexEntryDTO].self, forKey: key) {
                result[key.stringValue] = entries
                continue
            }

            if let entriesByCode = try? container.decode([String: MalieSetIndexEntryDTO].self, forKey: key) {
                result[key.stringValue] = Array(entriesByCode.values)
                continue
            }
        }

        setsByLanguage = result
    }
}

struct MalieSetIndexEntryDTO: Decodable {
    let path: String
    let name: String
    let num: Int
    let hash: String
    let abbr: String
}

private struct DynamicCodingKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(stringValue: String) {
        self.stringValue = stringValue
        intValue = nil
    }

    init(intValue: Int) {
        stringValue = "\(intValue)"
        self.intValue = intValue
    }
}
