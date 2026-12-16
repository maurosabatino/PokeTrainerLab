import Foundation
import PokeTrainerLabDomain

enum SQLDebugQueryCatalog {
    static func markdown(scope: DataQualityScope) -> String {
        let filter = sqlFilter(scope: scope)
        return """
        ```sql
        -- Cards without images
        SELECT id, language, set_code, name, variant_id
        FROM pokemon_card
        WHERE (image_front IS NULL OR image_front = '')\(filter.cardAnd);

        -- Cards with unknown type
        SELECT id, language, set_code, name, variant_id
        FROM pokemon_card
        WHERE lower(card_type) = '\(CardType.unknown.rawValue)'\(filter.cardAnd);

        -- Duplicate variantID in the same language
        SELECT variant_id, language, COUNT(*) AS count
        FROM pokemon_card
        \(filter.cardWhere)
        GROUP BY variant_id, language
        HAVING COUNT(*) > 1;

        -- Negative ownership rows
        SELECT variant_id, copies_count
        FROM card_ownership
        WHERE copies_count < 0;

        -- Cards per set
        SELECT set_code, language, COUNT(*) AS count
        FROM pokemon_card
        \(filter.cardWhere)
        GROUP BY set_code, language
        ORDER BY language, set_code;

        -- Cards per language
        SELECT language, COUNT(*) AS count
        FROM pokemon_card
        \(filter.cardWhere)
        GROUP BY language;

        -- Cards without rule blocks
        SELECT id, language, set_code, name, variant_id
        FROM pokemon_card
        WHERE (rules_json IS NULL OR rules_json = '' OR rules_json = '[]')\(filter.cardAnd);
        ```
        """
    }

    private static func sqlFilter(scope: DataQualityScope) -> (cardWhere: String, cardAnd: String) {
        switch scope {
        case .database:
            return ("", "")
        case let .set(code, language):
            let escapedCode = code.replacingOccurrences(of: "'", with: "''")
            let escapedLanguage = language.replacingOccurrences(of: "'", with: "''")
            let condition = "set_code = '\(escapedCode)' AND language = '\(escapedLanguage)'"
            return ("WHERE \(condition)", " AND \(condition)")
        }
    }
}
